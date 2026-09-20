import { ArticleItem, FeedLoadResult, RssSource, fetchFeed, fetchFeedFast } from './RssService';
import { FAVORITE_TAG_DEFAULT_ID, FAVORITE_TAG_DEFAULT_NAME, FavoriteArticleRecord, FavoriteTag } from './FavoriteData';
import { hasRssPersistence, loadStoredFavoriteArticles, loadStoredFavoriteTags, loadStoredSourceUrls, saveStoredFavoriteArticles, saveStoredFavoriteTags, saveStoredSourceUrls } from './RssPersistence';

export class RefreshAllResult {
  totalCount: number = 0;
  successCount: number = 0;
  failedCount: number = 0;
}

class RefreshTaskResult {
  sourceId: string = '';
  sourceSnapshot: RssSource = new RssSource();
  fetchedSource: RssSource = new RssSource();
  fetchedArticles: ArticleItem[] = [];
  success: boolean = false;
}

let sourcesStore: RssSource[] = [];
let articlesStore: ArticleItem[] = [];
let favoriteArticleRecordsStore: FavoriteArticleRecord[] = [];
let favoriteTagsStore: FavoriteTag[] = [];
let currentArticleStore: ArticleItem | null = null;
let storeHydrated: boolean = false;
let favoritesHydrated: boolean = false;

export function getSources(): RssSource[] {
  ensureStoreHydrated();
  const result: RssSource[] = [];
  for (let index = 0; index < sourcesStore.length; index += 1) {
    result.push(cloneSource(sourcesStore[index]));
  }
  return result;
}

export function getArticles(): ArticleItem[] {
  ensureStoreHydrated();
  const result: ArticleItem[] = [];
  for (let index = 0; index < articlesStore.length; index += 1) {
    result.push(cloneArticle(articlesStore[index]));
  }
  result.sort((left: ArticleItem, right: ArticleItem) => right.publishedAtMs - left.publishedAtMs);
  return result;
}

export function getCurrentArticle(): ArticleItem | null {
  ensureStoreHydrated();
  if (currentArticleStore === null) {
    return null;
  }
  return cloneArticle(currentArticleStore);
}

export function setCurrentArticle(article: ArticleItem): void {
  ensureStoreHydrated();
  currentArticleStore = cloneArticle(article);
}

export function getFavoriteArticles(): ArticleItem[] {
  ensureStoreHydrated();
  const result: ArticleItem[] = [];
  for (let index = 0; index < favoriteArticleRecordsStore.length; index += 1) {
    result.push(cloneArticle(favoriteArticleRecordsStore[index].article));
  }
  result.sort((left: ArticleItem, right: ArticleItem) => right.publishedAtMs - left.publishedAtMs);
  return result;
}

export function getFavoriteArticleRecords(): FavoriteArticleRecord[] {
  ensureStoreHydrated();
  const result: FavoriteArticleRecord[] = [];
  for (let index = 0; index < favoriteArticleRecordsStore.length; index += 1) {
    result.push(cloneFavoriteArticleRecord(favoriteArticleRecordsStore[index]));
  }
  result.sort((left: FavoriteArticleRecord, right: FavoriteArticleRecord) => right.article.publishedAtMs - left.article.publishedAtMs);
  return result;
}

export function getFavoriteTags(): FavoriteTag[] {
  ensureStoreHydrated();
  const result: FavoriteTag[] = [];
  for (let index = 0; index < favoriteTagsStore.length; index += 1) {
    result.push(cloneFavoriteTag(favoriteTagsStore[index]));
  }
  return result;
}

export function isFavoriteArticle(articleId: string): boolean {
  ensureStoreHydrated();
  for (let index = 0; index < favoriteArticleRecordsStore.length; index += 1) {
    if (favoriteArticleRecordsStore[index].article.id === articleId) {
      return true;
    }
  }
  return false;
}

export function getFavoriteArticleTagId(articleId: string): string {
  ensureStoreHydrated();
  for (let index = 0; index < favoriteArticleRecordsStore.length; index += 1) {
    if (favoriteArticleRecordsStore[index].article.id === articleId) {
      return favoriteArticleRecordsStore[index].tagId;
    }
  }
  return FAVORITE_TAG_DEFAULT_ID;
}

export function createFavoriteTag(name: string): FavoriteTag {
  ensureStoreHydrated();
  const normalizedName: string = name.trim();
  if (!normalizedName.length) {
    return ensureDefaultFavoriteTag();
  }

  for (let index = 0; index < favoriteTagsStore.length; index += 1) {
    if (favoriteTagsStore[index].name === normalizedName) {
      return cloneFavoriteTag(favoriteTagsStore[index]);
    }
  }

  const tag: FavoriteTag = new FavoriteTag();
  tag.id = makeFavoriteTagId(normalizedName);
  tag.name = normalizedName;
  favoriteTagsStore.push(cloneFavoriteTag(tag));
  persistFavorites();
  return cloneFavoriteTag(tag);
}

export function deleteFavoriteTag(tagId: string): void {
  ensureStoreHydrated();
  const normalizedTagId: string = tagId.trim();
  if (!normalizedTagId.length || normalizedTagId === FAVORITE_TAG_DEFAULT_ID) {
    return;
  }

  let tagFound: boolean = false;
  const nextTags: FavoriteTag[] = [];
  for (let index = 0; index < favoriteTagsStore.length; index += 1) {
    const tag: FavoriteTag = favoriteTagsStore[index];
    if (tag.id === normalizedTagId) {
      tagFound = true;
      continue;
    }
    nextTags.push(cloneFavoriteTag(tag));
  }

  if (!tagFound) {
    return;
  }

  favoriteTagsStore = nextTags;
  ensureDefaultFavoriteTag();

  for (let index = 0; index < favoriteArticleRecordsStore.length; index += 1) {
    if (favoriteArticleRecordsStore[index].tagId === normalizedTagId) {
      favoriteArticleRecordsStore[index].tagId = FAVORITE_TAG_DEFAULT_ID;
    }
  }

  persistFavorites();
}

export function saveFavoriteArticle(article: ArticleItem, tagId: string): void {
  ensureStoreHydrated();
  const normalizedTagId: string = ensureFavoriteTagId(tagId);

  for (let index = 0; index < favoriteArticleRecordsStore.length; index += 1) {
    if (favoriteArticleRecordsStore[index].article.id === article.id) {
      favoriteArticleRecordsStore[index].article = cloneArticle(article);
      favoriteArticleRecordsStore[index].tagId = normalizedTagId;
      persistFavorites();
      return;
    }
  }

  const record: FavoriteArticleRecord = new FavoriteArticleRecord();
  record.article = cloneArticle(article);
  record.tagId = normalizedTagId;
  favoriteArticleRecordsStore.unshift(record);
  persistFavorites();
}

export function removeFavoriteArticle(articleId: string): void {
  ensureStoreHydrated();
  const nextFavorites: FavoriteArticleRecord[] = [];
  for (let index = 0; index < favoriteArticleRecordsStore.length; index += 1) {
    if (favoriteArticleRecordsStore[index].article.id !== articleId) {
      nextFavorites.push(cloneFavoriteArticleRecord(favoriteArticleRecordsStore[index]));
    }
  }
  favoriteArticleRecordsStore = nextFavorites;
  persistFavorites();
}

export function toggleFavoriteArticle(article: ArticleItem): boolean {
  ensureStoreHydrated();
  if (isFavoriteArticle(article.id)) {
    removeFavoriteArticle(article.id);
    return false;
  }
  saveFavoriteArticle(article, FAVORITE_TAG_DEFAULT_ID);
  return true;
}

export async function importSource(url: string): Promise<RssSource> {
  ensureStoreHydrated();
  const trimmedUrl: string = url.trim();
  for (let index = 0; index < sourcesStore.length; index += 1) {
    if (sourcesStore[index].url === trimmedUrl) {
      return refreshSource(sourcesStore[index].id);
    }
  }

  const feed: FeedLoadResult = await fetchFeed(trimmedUrl);
  sourcesStore.unshift(cloneSource(feed.source));
  mergeArticles(feed.source.id, feed.articles);
  persistSources();
  return cloneSource(feed.source);
}

export async function refreshSource(sourceId: string): Promise<RssSource> {
  ensureStoreHydrated();
  let target: RssSource | null = null;
  for (let index = 0; index < sourcesStore.length; index += 1) {
    if (sourcesStore[index].id === sourceId) {
      target = sourcesStore[index];
      break;
    }
  }

  if (target === null) {
    throw new Error('RSS 源不存在');
  }

  const feed: FeedLoadResult = await fetchFeed(target.url);
  const updatedSource: RssSource = applyFetchedSource(sourceId, cloneSource(target), feed.source, feed.articles);
  persistSources();
  return cloneSource(updatedSource);
}

export async function refreshAllSources(): Promise<RefreshAllResult> {
  ensureStoreHydrated();
  const snapshot: RssSource[] = getSources();
  const tasks: Promise<RefreshTaskResult>[] = [];
  const summary: RefreshAllResult = new RefreshAllResult();
  summary.totalCount = snapshot.length;

  for (let index = 0; index < snapshot.length; index += 1) {
    tasks.push(runRefreshTask(snapshot[index]));
  }

  const taskResults: RefreshTaskResult[] = await Promise.all(tasks);
  let hasSuccessfulRefresh: boolean = false;

  for (let index = 0; index < taskResults.length; index += 1) {
    const taskResult: RefreshTaskResult = taskResults[index];
    if (!taskResult.success) {
      summary.failedCount += 1;
      continue;
    }

    applyFetchedSource(taskResult.sourceId, taskResult.sourceSnapshot, taskResult.fetchedSource, taskResult.fetchedArticles);
    summary.successCount += 1;
    hasSuccessfulRefresh = true;
  }

  if (hasSuccessfulRefresh) {
    persistSources();
  }

  return summary;
}

export function removeSource(sourceId: string): void {
  ensureStoreHydrated();
  const nextSources: RssSource[] = [];
  for (let index = 0; index < sourcesStore.length; index += 1) {
    if (sourcesStore[index].id !== sourceId) {
      nextSources.push(cloneSource(sourcesStore[index]));
    }
  }
  sourcesStore = nextSources;

  const nextArticles: ArticleItem[] = [];
  for (let index = 0; index < articlesStore.length; index += 1) {
    if (articlesStore[index].sourceId !== sourceId) {
      nextArticles.push(cloneArticle(articlesStore[index]));
    }
  }
  articlesStore = nextArticles;

  if (currentArticleStore !== null && currentArticleStore.sourceId === sourceId) {
    currentArticleStore = null;
  }
  persistSources();
}

function mergeArticles(sourceId: string, incomingArticles: ArticleItem[]): void {
  const nextArticles: ArticleItem[] = [];
  for (let index = 0; index < articlesStore.length; index += 1) {
    if (articlesStore[index].sourceId !== sourceId) {
      nextArticles.push(cloneArticle(articlesStore[index]));
    }
  }

  for (let index = 0; index < incomingArticles.length; index += 1) {
    const article: ArticleItem = cloneArticle(incomingArticles[index]);
    article.sourceId = sourceId;
    nextArticles.push(article);
  }

  nextArticles.sort((left: ArticleItem, right: ArticleItem) => right.publishedAtMs - left.publishedAtMs);
  articlesStore = nextArticles;
}

async function runRefreshTask(source: RssSource): Promise<RefreshTaskResult> {
  const taskResult: RefreshTaskResult = new RefreshTaskResult();
  taskResult.sourceId = source.id;
  taskResult.sourceSnapshot = cloneSource(source);

  try {
    const feed: FeedLoadResult = await fetchFeedFast(source.url);
    taskResult.fetchedSource = cloneSource(feed.source);
    taskResult.fetchedArticles = cloneArticles(feed.articles);
    taskResult.success = true;
  } catch (error) {
    taskResult.success = false;
  }

  return taskResult;
}

function applyFetchedSource(sourceId: string, previousSource: RssSource, fetchedSource: RssSource, fetchedArticles: ArticleItem[]): RssSource {
  const updatedSource: RssSource = cloneSource(previousSource);
  updatedSource.title = fetchedSource.title;
  updatedSource.description = fetchedSource.description;
  updatedSource.articleCount = fetchedArticles.length;
  updatedSource.lastFetchedAt = Date.now();

  for (let index = 0; index < sourcesStore.length; index += 1) {
    if (sourcesStore[index].id === sourceId) {
      sourcesStore[index] = cloneSource(updatedSource);
      break;
    }
  }

  mergeArticles(sourceId, fetchedArticles);
  return updatedSource;
}

function ensureStoreHydrated(): void {
  if (!hasRssPersistence()) {
    return;
  }

  if (!storeHydrated) {
    storeHydrated = true;
    const storedUrls: string[] = loadStoredSourceUrls();
    for (let index = 0; index < storedUrls.length; index += 1) {
      sourcesStore.push(buildStoredSource(storedUrls[index]));
    }
  }

  if (!favoritesHydrated) {
    favoritesHydrated = true;
    favoriteTagsStore = loadStoredFavoriteTags();
    ensureDefaultFavoriteTag();
    favoriteArticleRecordsStore = normalizeFavoriteArticleRecords(loadStoredFavoriteArticles());
    persistFavorites();
  }
}

function persistSources(): void {
  const urls: string[] = [];
  for (let index = 0; index < sourcesStore.length; index += 1) {
    urls.push(sourcesStore[index].url);
  }
  saveStoredSourceUrls(urls);
}

function persistFavorites(): void {
  saveStoredFavoriteTags(favoriteTagsStore);
  saveStoredFavoriteArticles(favoriteArticleRecordsStore);
}

function cloneSource(source: RssSource): RssSource {
  const result: RssSource = new RssSource();
  result.id = source.id;
  result.url = source.url;
  result.title = source.title;
  result.description = source.description;
  result.articleCount = source.articleCount;
  result.lastFetchedAt = source.lastFetchedAt;
  return result;
}

function cloneArticle(article: ArticleItem): ArticleItem {
  const result: ArticleItem = new ArticleItem();
  result.id = article.id;
  result.sourceId = article.sourceId;
  result.sourceTitle = article.sourceTitle;
  result.title = article.title;
  result.link = article.link;
  result.summary = article.summary;
  result.publishedAt = article.publishedAt;
  result.publishedAtMs = article.publishedAtMs;
  result.imageUrl = article.imageUrl;
  return result;
}

function cloneFavoriteTag(tag: FavoriteTag): FavoriteTag {
  const result: FavoriteTag = new FavoriteTag();
  result.id = tag.id;
  result.name = tag.name;
  return result;
}

function cloneFavoriteArticleRecord(record: FavoriteArticleRecord): FavoriteArticleRecord {
  const result: FavoriteArticleRecord = new FavoriteArticleRecord();
  result.article = cloneArticle(record.article);
  result.tagId = record.tagId;
  return result;
}

function cloneArticles(articles: ArticleItem[]): ArticleItem[] {
  const result: ArticleItem[] = [];
  for (let index = 0; index < articles.length; index += 1) {
    result.push(cloneArticle(articles[index]));
  }
  return result;
}

function ensureDefaultFavoriteTag(): FavoriteTag {
  for (let index = 0; index < favoriteTagsStore.length; index += 1) {
    if (favoriteTagsStore[index].id === FAVORITE_TAG_DEFAULT_ID) {
      return cloneFavoriteTag(favoriteTagsStore[index]);
    }
  }

  const tag: FavoriteTag = new FavoriteTag();
  tag.id = FAVORITE_TAG_DEFAULT_ID;
  tag.name = FAVORITE_TAG_DEFAULT_NAME;
  favoriteTagsStore.unshift(tag);
  return cloneFavoriteTag(tag);
}

function ensureFavoriteTagId(tagId: string): string {
  const normalizedTagId: string = tagId.trim();
  if (!normalizedTagId.length) {
    return FAVORITE_TAG_DEFAULT_ID;
  }

  for (let index = 0; index < favoriteTagsStore.length; index += 1) {
    if (favoriteTagsStore[index].id === normalizedTagId) {
      return normalizedTagId;
    }
  }

  return ensureDefaultFavoriteTag().id;
}

function normalizeFavoriteArticleRecords(records: FavoriteArticleRecord[]): FavoriteArticleRecord[] {
  const result: FavoriteArticleRecord[] = [];
  for (let index = 0; index < records.length; index += 1) {
    const nextRecord: FavoriteArticleRecord = cloneFavoriteArticleRecord(records[index]);
    nextRecord.tagId = ensureFavoriteTagId(nextRecord.tagId);
    result.push(nextRecord);
  }
  return result;
}

function makeFavoriteTagId(seed: string): string {
  let hash: number = 0;
  for (let index = 0; index < seed.length; index += 1) {
    hash = ((hash << 5) - hash) + seed.charCodeAt(index);
    hash |= 0;
  }
  const normalizedHash: number = Math.abs(hash);
  return `tag_${normalizedHash}_${seed.length}`;
}

function buildStoredSource(url: string): RssSource {
  const source: RssSource = new RssSource();
  source.id = makeSourceId(url);
  source.url = url;
  source.title = getSourceHost(url);
  source.description = '';
  source.articleCount = 0;
  source.lastFetchedAt = 0;
  return source;
}

function getSourceHost(url: string): string {
  const match: RegExpMatchArray | null = url.match(/^https?:\/\/([^/]+)/i);
  if (match && match[1]) {
    return match[1];
  }
  return '已保存源';
}

function makeSourceId(seed: string): string {
  let hash: number = 0;
  for (let index = 0; index < seed.length; index += 1) {
    hash = ((hash << 5) - hash) + seed.charCodeAt(index);
    hash |= 0;
  }
  return `rss_${Math.abs(hash)}`;
}
