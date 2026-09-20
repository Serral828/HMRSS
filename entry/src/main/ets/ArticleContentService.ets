import { http } from '@kit.NetworkKit';
import { ArticleItem } from './RssService';

const ARTICLE_CONNECT_TIMEOUT_MS: number = 12000;
const ARTICLE_READ_TIMEOUT_MS: number = 20000;
const READABLE_CACHE_LIMIT: number = 16;
const READABLE_BLOCK_TEXT: string = 'text';
const READABLE_BLOCK_IMAGE: string = 'image';

class ReadableContentCacheEntry {
  key: string = '';
  content: ArticleReadableContent = new ArticleReadableContent();
}

class ReadableContentPendingEntry {
  key: string = '';
  promise: Promise<ArticleReadableContent> | null = null;
}

const readableContentCache: ReadableContentCacheEntry[] = [];
const readableContentPendingEntries: ReadableContentPendingEntry[] = [];

export function clearReadableContentCache(): void {
  readableContentCache.splice(0, readableContentCache.length);
  readableContentPendingEntries.splice(0, readableContentPendingEntries.length);
}

export class ArticleReadableBlock {
  kind: string = READABLE_BLOCK_TEXT;
  text: string = '';
  imageUrl: string = '';
}

export class ArticleReadableContent {
  title: string = '';
  sourceTitle: string = '';
  publishedAt: string = '';
  paragraphs: string[] = [];
  imageUrls: string[] = [];
  blocks: ArticleReadableBlock[] = [];
}

export async function loadReadableArticle(article: ArticleItem): Promise<ArticleReadableContent> {
  const cacheKey: string = buildReadableCacheKey(article);
  const cachedContent: ArticleReadableContent | null = getCachedReadableContent(cacheKey);
  if (cachedContent !== null) {
    return cachedContent;
  }

  const pendingContent: Promise<ArticleReadableContent> | null = getPendingReadableContent(cacheKey);
  if (pendingContent !== null) {
    return pendingContent;
  }

  const requestPromise: Promise<ArticleReadableContent> = (async () => {
    const result: ArticleReadableContent = new ArticleReadableContent();
    result.title = article.title;
    result.sourceTitle = article.sourceTitle;
    result.publishedAt = article.publishedAt;

    let html: string = '';
    try {
      html = await requestArticleHtml(article.link);
    } catch (error) {
    }

    if (html.length > 0) {
      const contentHtml: string = extractReadableHtml(html);
      result.blocks = extractReadableBlocks(contentHtml, article.link);
      fillContentIndexes(result);
    }

    if (result.blocks.length === 0) {
      if (article.summary.trim().length > 0) {
        result.blocks.push(createTextBlock(article.summary.trim()));
      } else if (article.title.trim().length > 0) {
        result.blocks.push(createTextBlock(article.title.trim()));
      }
      fillContentIndexes(result);
    }

    saveCachedReadableContent(cacheKey, result);
    return cloneReadableContent(result);
  })().finally(() => {
    clearPendingReadableContent(cacheKey);
  });

  savePendingReadableContent(cacheKey, requestPromise);
  return requestPromise;
}

export function splitTextToParagraphs(value: string): string[] {
  const rows: string[] = value.replace(/\r/g, '').split('\n');
  const result: string[] = [];
  let currentBlock: string = '';

  for (let index = 0; index < rows.length; index += 1) {
    const row: string = rows[index].trim();
    if (!row.length) {
      if (currentBlock.length > 0) {
        result.push(currentBlock.trim());
        currentBlock = '';
      }
      continue;
    }

    if (currentBlock.length > 0) {
      currentBlock += '\n';
    }
    currentBlock += row;
  }

  if (currentBlock.length > 0) {
    result.push(currentBlock.trim());
  }

  return result;
}

export function buildTranslatedBlocks(sourceBlocks: ArticleReadableBlock[], translatedParagraphs: string[]): ArticleReadableBlock[] {
  const blocks: ArticleReadableBlock[] = [];
  let translatedIndex: number = 0;

  for (let index = 0; index < sourceBlocks.length; index += 1) {
    const sourceBlock: ArticleReadableBlock = sourceBlocks[index];
    const nextBlock: ArticleReadableBlock = new ArticleReadableBlock();
    nextBlock.kind = sourceBlock.kind;
    nextBlock.imageUrl = sourceBlock.imageUrl;

    if (sourceBlock.kind === READABLE_BLOCK_IMAGE) {
      nextBlock.text = '';
    } else {
      if (translatedIndex < translatedParagraphs.length && translatedParagraphs[translatedIndex].trim().length > 0) {
        nextBlock.text = translatedParagraphs[translatedIndex].trim();
        translatedIndex += 1;
      } else {
        nextBlock.text = sourceBlock.text;
      }
    }

    blocks.push(nextBlock);
  }

  while (translatedIndex < translatedParagraphs.length) {
    const text: string = translatedParagraphs[translatedIndex].trim();
    translatedIndex += 1;
    if (!text.length) {
      continue;
    }
    blocks.push(createTextBlock(text));
  }

  return blocks;
}

function buildReadableCacheKey(article: ArticleItem): string {
  if (article.id.trim().length > 0) {
    return article.id.trim();
  }
  return article.link.trim();
}

function getCachedReadableContent(cacheKey: string): ArticleReadableContent | null {
  for (let index = 0; index < readableContentCache.length; index += 1) {
    const entry: ReadableContentCacheEntry = readableContentCache[index];
    if (entry.key === cacheKey) {
      return cloneReadableContent(entry.content);
    }
  }
  return null;
}

function saveCachedReadableContent(cacheKey: string, content: ArticleReadableContent): void {
  for (let index = 0; index < readableContentCache.length; index += 1) {
    if (readableContentCache[index].key === cacheKey) {
      readableContentCache.splice(index, 1);
      break;
    }
  }

  const entry: ReadableContentCacheEntry = new ReadableContentCacheEntry();
  entry.key = cacheKey;
  entry.content = cloneReadableContent(content);
  readableContentCache.unshift(entry);

  while (readableContentCache.length > READABLE_CACHE_LIMIT) {
    readableContentCache.pop();
  }
}

function getPendingReadableContent(cacheKey: string): Promise<ArticleReadableContent> | null {
  for (let index = 0; index < readableContentPendingEntries.length; index += 1) {
    if (readableContentPendingEntries[index].key === cacheKey) {
      return readableContentPendingEntries[index].promise;
    }
  }
  return null;
}

function savePendingReadableContent(cacheKey: string, promise: Promise<ArticleReadableContent>): void {
  clearPendingReadableContent(cacheKey);
  const entry: ReadableContentPendingEntry = new ReadableContentPendingEntry();
  entry.key = cacheKey;
  entry.promise = promise;
  readableContentPendingEntries.unshift(entry);
}

function clearPendingReadableContent(cacheKey: string): void {
  for (let index = 0; index < readableContentPendingEntries.length; index += 1) {
    if (readableContentPendingEntries[index].key === cacheKey) {
      readableContentPendingEntries.splice(index, 1);
      return;
    }
  }
}

function cloneReadableContent(content: ArticleReadableContent): ArticleReadableContent {
  const nextContent: ArticleReadableContent = new ArticleReadableContent();
  nextContent.title = content.title;
  nextContent.sourceTitle = content.sourceTitle;
  nextContent.publishedAt = content.publishedAt;

  for (let index = 0; index < content.paragraphs.length; index += 1) {
    nextContent.paragraphs.push(content.paragraphs[index]);
  }

  for (let index = 0; index < content.imageUrls.length; index += 1) {
    nextContent.imageUrls.push(content.imageUrls[index]);
  }

  for (let index = 0; index < content.blocks.length; index += 1) {
    nextContent.blocks.push(cloneReadableBlock(content.blocks[index]));
  }

  return nextContent;
}

function cloneReadableBlock(block: ArticleReadableBlock): ArticleReadableBlock {
  const nextBlock: ArticleReadableBlock = new ArticleReadableBlock();
  nextBlock.kind = block.kind;
  nextBlock.text = block.text;
  nextBlock.imageUrl = block.imageUrl;
  return nextBlock;
}

function requestArticleHtml(url: string): Promise<string> {
  const client = http.createHttp();
  return client.request(url, {
    method: http.RequestMethod.GET,
    expectDataType: http.HttpDataType.STRING,
    connectTimeout: ARTICLE_CONNECT_TIMEOUT_MS,
    readTimeout: ARTICLE_READ_TIMEOUT_MS,
    header: {
      Accept: 'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      'User-Agent': 'HMRSS/1.0'
    }
  }).then((response: http.HttpResponse) => {
    try {
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error(`文章抓取失败（${response.responseCode}）`);
      }
      return String(response.result ?? '');
    } finally {
      client.destroy();
    }
  }).catch((error: Error) => {
    client.destroy();
    throw error;
  });
}

function extractReadableHtml(html: string): string {
  let content: string = html;
  content = stripTagBlocks(content, 'script');
  content = stripTagBlocks(content, 'style');
  content = stripTagBlocks(content, 'noscript');
  content = stripTagBlocks(content, 'iframe');
  content = stripTagBlocks(content, 'svg');
  content = content.replace(/<!--[\s\S]*?-->/g, ' ');

  const bodyMatch: RegExpMatchArray | null = content.match(/<body\b[^>]*>([\s\S]*?)<\/body>/i);
  if (bodyMatch && bodyMatch[1]) {
    content = bodyMatch[1];
  }

  content = removeNoiseBlocks(content);
  const candidate: string = selectBestContentCandidate(content);
  if (candidate.length > 0) {
    return candidate;
  }
  return content;
}

function stripTagBlocks(html: string, tagName: string): string {
  const pattern: RegExp = new RegExp(`<${tagName}\\b[^>]*>[\\s\\S]*?<\\/${tagName}>`, 'gi');
  return html.replace(pattern, ' ');
}

function removeNoiseBlocks(html: string): string {
  let content: string = html;
  const noisePattern: RegExp = /<(div|section|aside|nav|header|footer|ul|ol)\b([^>]*)>[\s\S]*?<\/\1>/gi;
  let previous: string = '';

  while (previous !== content) {
    previous = content;
    content = content.replace(noisePattern, (match: string, _tag: string, attributes: string): string => {
      return shouldRemoveBlock(attributes) ? ' ' : match;
    });
  }

  return content;
}

function shouldRemoveBlock(attributes: string): boolean {
  if (!attributes.length) {
    return false;
  }

  const lowerAttributes: string = attributes.toLowerCase();
  const keywords: string[] = [
    'comment', 'footer', 'header', 'nav', 'menu', 'share', 'toolbar', 'related', 'recommend',
    'subscribe', 'login', 'register', 'copyright', 'advert', 'ads', 'social', 'breadcrumb',
    'sidebar', 'author-box', 'pagination', 'next-post', 'prev-post'
  ];

  for (let index = 0; index < keywords.length; index += 1) {
    if (lowerAttributes.indexOf(keywords[index]) >= 0) {
      return true;
    }
  }
  return false;
}

function selectBestContentCandidate(html: string): string {
  const candidates: string[] = [];
  pushTagCandidates(candidates, html, 'article');
  pushTagCandidates(candidates, html, 'main');
  pushTagCandidates(candidates, html, 'section');
  pushTagCandidates(candidates, html, 'div');

  let bestCandidate: string = '';
  let bestScore: number = 0;

  for (let index = 0; index < candidates.length; index += 1) {
    const candidate: string = candidates[index];
    const score: number = scoreContentCandidate(candidate);
    if (score > bestScore) {
      bestScore = score;
      bestCandidate = candidate;
    }
  }

  return bestCandidate;
}

function pushTagCandidates(target: string[], html: string, tagName: string): void {
  const pattern: RegExp = new RegExp(`<${tagName}\\b([^>]*)>([\\s\\S]*?)<\\/${tagName}>`, 'gi');
  let match: RegExpExecArray | null = pattern.exec(html);
  while (match !== null) {
    const attributes: string = match[1] || '';
    const content: string = match[2] || '';
    if (isContentContainer(attributes, content)) {
      target.push(content);
    }
    match = pattern.exec(html);
  }
}

function isContentContainer(attributes: string, content: string): boolean {
  const textLength: number = plainTextLength(content);
  if (textLength < 120) {
    return false;
  }

  const lowerAttributes: string = attributes.toLowerCase();
  const positiveKeywords: string[] = [
    'article', 'content', 'post', 'entry', 'story', 'detail', 'main', 'body', 'text', 'news', 'read'
  ];

  for (let index = 0; index < positiveKeywords.length; index += 1) {
    if (lowerAttributes.indexOf(positiveKeywords[index]) >= 0) {
      return true;
    }
  }

  return countParagraphLikeBlocks(content) >= 3;
}

function scoreContentCandidate(html: string): number {
  const textLength: number = plainTextLength(html);
  const paragraphCount: number = countParagraphLikeBlocks(html);
  const imageCount: number = countImageBlocks(html);
  return textLength + paragraphCount * 120 + imageCount * 60;
}

function countParagraphLikeBlocks(html: string): number {
  const matches: RegExpMatchArray | null = html.match(/<(p|h1|h2|h3|h4|h5|h6|li|blockquote|pre)\b/gi);
  return matches ? matches.length : 0;
}

function countImageBlocks(html: string): number {
  const matches: RegExpMatchArray | null = html.match(/<img\b/gi);
  return matches ? matches.length : 0;
}

function plainTextLength(html: string): number {
  const text: string = decodeHtml(
    html
      .replace(/<br\s*\/?>/gi, '\n')
      .replace(/<\/(p|div|li|section|article|main|h1|h2|h3|h4|h5|h6|blockquote|pre)>/gi, '\n')
      .replace(/<[^>]+>/g, ' ')
  ).replace(/\s+/g, ' ').trim();

  return text.length;
}

function extractReadableBlocks(html: string, articleLink: string): ArticleReadableBlock[] {
  const result: ArticleReadableBlock[] = [];
  const markerWrapped: string = wrapTextAndImageMarkers(html, articleLink);
  const rows: string[] = markerWrapped.replace(/\r/g, '').split('\n');

  for (let index = 0; index < rows.length; index += 1) {
    const row: string = rows[index].trim();
    if (!row.length) {
      continue;
    }

    const imageUrl: string = extractImageMarker(row);
    if (imageUrl.length) {
      if (!hasImageBlock(result, imageUrl)) {
        result.push(createImageBlock(imageUrl));
      }
      continue;
    }

    const text: string = normalizeParagraphText(row);
    if (text.length >= 4) {
      appendTextBlock(result, text);
    }
  }

  return result;
}

function appendFallbackImageBlocks(blocks: ArticleReadableBlock[], imageUrls: string[]): void {
  if (!imageUrls.length) {
    return;
  }

  let insertIndex: number = blocks.length;
  if (blocks.length > 2) {
    insertIndex = Math.min(blocks.length, 2);
  }

  for (let index = 0; index < imageUrls.length; index += 1) {
    const imageUrl: string = imageUrls[index];
    if (hasImageBlock(blocks, imageUrl)) {
      continue;
    }
    blocks.splice(insertIndex, 0, createImageBlock(imageUrl));
    insertIndex += 2;
    if (insertIndex > blocks.length) {
      insertIndex = blocks.length;
    }
  }
}

function extractFallbackImageUrls(html: string, articleLink: string): string[] {
  const result: string[] = [];
  const imageTagMatches: RegExpMatchArray | null = html.match(/<img\b[^>]*>/gi);
  if (imageTagMatches) {
    for (let index = 0; index < imageTagMatches.length; index += 1) {
      const imageUrl: string = extractImageUrlFromTag(imageTagMatches[index], articleLink);
      if (!imageUrl.length || hasStringValue(result, imageUrl)) {
        continue;
      }
      result.push(imageUrl);
      if (result.length >= 12) {
        return result;
      }
    }
  }

  const figurePattern: RegExp = /<(source|a)\b[^>]*(data-srcset|srcset|href)=["']([^"']+)["'][^>]*>/gi;
  let figureMatch: RegExpExecArray | null = figurePattern.exec(html);
  while (figureMatch !== null) {
    const rawValue: string = figureMatch[3] || '';
    const imageUrl: string = resolveImageCandidate(rawValue, articleLink);
    if (imageUrl.length > 0 && !hasStringValue(result, imageUrl)) {
      result.push(imageUrl);
      if (result.length >= 12) {
        return result;
      }
    }
    figureMatch = figurePattern.exec(html);
  }

  return result;
}

function resolveImageCandidate(rawValue: string, articleLink: string): string {
  if (!rawValue.length) {
    return '';
  }

  const srcSetUrl: string = extractFirstUrlFromSrcSet(rawValue);
  if (srcSetUrl.length && isUsableImageUrl(srcSetUrl)) {
    return normalizeAssetUrl(decodeHtml(srcSetUrl), articleLink);
  }

  if (isUsableImageUrl(rawValue)) {
    return normalizeAssetUrl(decodeHtml(rawValue), articleLink);
  }

  return '';
}

function wrapTextAndImageMarkers(html: string, articleLink: string): string {
  let content: string = html;
  content = content.replace(/<figure\b[^>]*>/gi, '\n');
  content = content.replace(/<\/figure>/gi, '\n');
  content = content.replace(/<figcaption\b[^>]*>/gi, '\n');
  content = content.replace(/<\/figcaption>/gi, '\n');
  content = content.replace(/<br\s*\/?>/gi, '\n');
  content = content.replace(/<\/(p|h1|h2|h3|h4|h5|h6|li|blockquote|pre|div|section|article|main)>/gi, '\n');
  content = content.replace(/<li\b[^>]*>/gi, '\n• ');
  content = content.replace(/<img\b[^>]*>/gi, '\n');
  content = content.replace(/<[^>]+>/g, ' ');
  content = decodeHtml(content);
  content = content.replace(/[ \t]+\n/g, '\n');
  content = content.replace(/\n[ \t]+/g, '\n');
  content = content.replace(/\n{3,}/g, '\n\n');
  return content;
}

function extractImageMarker(value: string): string {
  const match: RegExpMatchArray | null = value.match(/^\[\[IMG:(.+)\]\]$/);
  if (match && match[1]) {
    return match[1].trim();
  }
  return '';
}

function appendTextBlock(result: ArticleReadableBlock[], text: string): void {
  if (!result.length) {
    result.push(createTextBlock(text));
    return;
  }

  const lastBlock: ArticleReadableBlock = result[result.length - 1];
  if (lastBlock.kind !== READABLE_BLOCK_TEXT) {
    result.push(createTextBlock(text));
    return;
  }

  if (shouldJoinTextBlocks(lastBlock.text, text)) {
    lastBlock.text = `${lastBlock.text}\n${text}`;
    return;
  }

  result.push(createTextBlock(text));
}

function shouldJoinTextBlocks(previousText: string, nextText: string): boolean {
  if (previousText.length <= 18 || nextText.length <= 18) {
    return true;
  }
  return false;
}

function normalizeParagraphText(value: string): string {
  return value.replace(/\s+/g, ' ').trim();
}

function extractImageUrlFromTag(tag: string, articleLink: string): string {
  const attributeNames: string[] = [
    'src', 'data-src', 'data-original', 'data-actualsrc', 'data-url', 'data-lazy-src'
  ];

  for (let index = 0; index < attributeNames.length; index += 1) {
    const value: string = extractAttributeValue(tag, attributeNames[index]);
    if (isUsableImageUrl(value)) {
      return normalizeAssetUrl(decodeHtml(value), articleLink);
    }
  }

  const srcSetValue: string = extractAttributeValue(tag, 'srcset');
  if (srcSetValue.length) {
    const resolvedUrl: string = extractFirstUrlFromSrcSet(srcSetValue);
    if (isUsableImageUrl(resolvedUrl)) {
      return normalizeAssetUrl(decodeHtml(resolvedUrl), articleLink);
    }
  }

  return '';
}

function extractAttributeValue(tag: string, attributeName: string): string {
  const pattern: RegExp = new RegExp(`${attributeName}\\s*=\\s*["']([^"']+)["']`, 'i');
  const match: RegExpMatchArray | null = tag.match(pattern);
  if (match && match[1]) {
    return match[1].trim();
  }
  return '';
}

function extractFirstUrlFromSrcSet(srcSetValue: string): string {
  const segments: string[] = srcSetValue.split(',');
  for (let index = 0; index < segments.length; index += 1) {
    const segment: string = segments[index].trim();
    if (!segment.length) {
      continue;
    }
    const parts: string[] = segment.split(/\s+/);
    if (parts.length > 0 && parts[0].length > 0) {
      return parts[0];
    }
  }
  return '';
}

function isUsableImageUrl(url: string): boolean {
  if (!url.length) {
    return false;
  }
  if (/^data:/i.test(url)) {
    return false;
  }
  if (/sprite|icon|avatar|logo/i.test(url)) {
    return false;
  }
  return true;
}

function hasImageBlock(blocks: ArticleReadableBlock[], imageUrl: string): boolean {
  for (let index = 0; index < blocks.length; index += 1) {
    if (blocks[index].kind === READABLE_BLOCK_IMAGE && blocks[index].imageUrl === imageUrl) {
      return true;
    }
  }
  return false;
}

function hasStringValue(items: string[], value: string): boolean {
  for (let index = 0; index < items.length; index += 1) {
    if (items[index] === value) {
      return true;
    }
  }
  return false;
}

function createTextBlock(text: string): ArticleReadableBlock {
  const block: ArticleReadableBlock = new ArticleReadableBlock();
  block.kind = READABLE_BLOCK_TEXT;
  block.text = text;
  return block;
}

function createImageBlock(imageUrl: string): ArticleReadableBlock {
  const block: ArticleReadableBlock = new ArticleReadableBlock();
  block.kind = READABLE_BLOCK_IMAGE;
  block.imageUrl = imageUrl;
  return block;
}

function fillContentIndexes(content: ArticleReadableContent): void {
  content.paragraphs = [];
  content.imageUrls = [];

  for (let index = 0; index < content.blocks.length; index += 1) {
    const block: ArticleReadableBlock = content.blocks[index];
    if (block.kind === READABLE_BLOCK_IMAGE) {
      if (block.imageUrl.length > 0) {
        content.imageUrls.push(block.imageUrl);
      }
    } else if (block.text.length > 0) {
      content.paragraphs.push(block.text);
    }
  }
}

function normalizeAssetUrl(url: string, articleLink: string): string {
  if (!url.length) {
    return '';
  }
  if (/^data:/i.test(url)) {
    return url;
  }
  if (/^https?:\/\//i.test(url)) {
    return url;
  }
  if (/^\/\//.test(url)) {
    const protocolMatch: RegExpMatchArray | null = articleLink.match(/^(https?):/i);
    const protocol: string = protocolMatch && protocolMatch[1] ? protocolMatch[1] : 'https';
    return `${protocol}:${url}`;
  }
  if (/^\//.test(url)) {
    const originMatch: RegExpMatchArray | null = articleLink.match(/^(https?:\/\/[^/]+)/i);
    if (originMatch && originMatch[1]) {
      return `${originMatch[1]}${url}`;
    }
  }

  const origin: string = extractUrlOrigin(articleLink);
  const articlePath: string = extractArticlePath(articleLink);
  const basePath: string = articlePath.replace(/[^/]+$/, '');
  const mergedPath: string = url.startsWith('./') || url.startsWith('../') ? `${basePath}${url}` : `${basePath}${url}`;
  const normalizedPath: string = normalizeUrlPath(mergedPath);
  if (origin.length && normalizedPath.length) {
    return `${origin}${normalizedPath}`;
  }

  return url;
}

function extractUrlOrigin(url: string): string {
  const match: RegExpMatchArray | null = url.match(/^(https?:\/\/[^/]+)/i);
  if (match && match[1]) {
    return match[1];
  }
  return '';
}

function extractArticlePath(url: string): string {
  const origin: string = extractUrlOrigin(url);
  if (!origin.length) {
    return '/';
  }

  let path: string = url.slice(origin.length);
  const hashIndex: number = path.indexOf('#');
  if (hashIndex >= 0) {
    path = path.slice(0, hashIndex);
  }
  const queryIndex: number = path.indexOf('?');
  if (queryIndex >= 0) {
    path = path.slice(0, queryIndex);
  }
  if (!path.length) {
    return '/';
  }
  return path;
}

function normalizeUrlPath(path: string): string {
  const segments: string[] = path.split('/');
  const result: string[] = [];

  for (let index = 0; index < segments.length; index += 1) {
    const segment: string = segments[index];
    if (!segment.length || segment === '.') {
      continue;
    }
    if (segment === '..') {
      if (result.length > 0) {
        result.pop();
      }
      continue;
    }
    result.push(segment);
  }

  return `/${result.join('/')}`;
}

function detectImageMimeType(imageUrl: string): string {
  const lowerUrl: string = imageUrl.toLowerCase();
  if (lowerUrl.indexOf('.png') >= 0) {
    return 'image/png';
  }
  if (lowerUrl.indexOf('.webp') >= 0) {
    return 'image/webp';
  }
  if (lowerUrl.indexOf('.gif') >= 0) {
    return 'image/gif';
  }
  if (lowerUrl.indexOf('.svg') >= 0) {
    return 'image/svg+xml';
  }
  if (lowerUrl.indexOf('.avif') >= 0) {
    return 'image/avif';
  }
  return 'image/jpeg';
}

function decodeHtml(value: string): string {
  return value
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, '\'')
    .replace(/&#x27;/g, '\'')
    .replace(/&nbsp;/g, ' ');
}
