import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { AiModelConfig, DEFAULT_SILICONFLOW_MODEL_CONFIG_ID, DEFAULT_SILICONFLOW_MODEL_ID, DEFAULT_SILICONFLOW_MODEL_NAME } from './AiModelConfig';
import { ArticleItem } from './RssService';
import { FAVORITE_TAG_DEFAULT_ID, FavoriteArticleRecord, FavoriteTag } from './FavoriteData';

const STORE_NAME: string = 'hmrss_store';
const SOURCES_KEY: string = 'rss_source_urls';
const THEME_KEY: string = 'theme_mode';
const AI_API_KEY: string = 'ai_api_key';
const AI_MODEL_CONFIGS_KEY: string = 'ai_model_configs';
const AI_SELECTED_MODEL_ID_KEY: string = 'ai_selected_model_id';
const AI_SERVICE_MODE_KEY: string = 'ai_service_mode';
const AI_PLAN_TOKEN_KEY: string = 'ai_plan_token';
const AI_PLAN_EMAIL_KEY: string = 'ai_plan_email';
const AI_PLAN_EXPIRE_AT_KEY: string = 'ai_plan_expire_at';
const AI_PLAN_USED_COUNT_KEY: string = 'ai_plan_used_count';
const AI_PLAN_VIP_KEY: string = 'ai_plan_vip';
const FORUM_TOKEN_KEY: string = 'forum_token';
const FORUM_EMAIL_KEY: string = 'forum_email';
const FORUM_USERNAME_KEY: string = 'forum_username';
const FORUM_AVATAR_KEY: string = 'forum_avatar';
const FAVORITES_KEY: string = 'favorite_articles';
const FAVORITE_TAGS_KEY: string = 'favorite_tags';
const AI_TRANSLATE_LANGUAGE_KEY: string = 'ai_translate_language';

export const AI_SERVICE_MODE_PERSONAL: string = 'personal';
export const AI_SERVICE_MODE_PLAN: string = 'plan';

let rssPreferences: preferences.Preferences | null = null;

export function initRssPersistence(context: common.UIAbilityContext): void {
  if (rssPreferences !== null) {
    return;
  }

  try {
    const options: preferences.Options = { name: STORE_NAME };
    rssPreferences = preferences.getPreferencesSync(context, options);
  } catch (error) {
    rssPreferences = null;
  }
}

export function hasRssPersistence(): boolean {
  return rssPreferences !== null;
}

export function loadStoredSourceUrls(): string[] {
  if (rssPreferences === null) {
    return [];
  }

  try {
    const rawValue: preferences.ValueType = rssPreferences.getSync(SOURCES_KEY, '');
    const rawText: string = String(rawValue);
    if (!rawText.length) {
      return [];
    }

    const urlItems: string[] = rawText.split('\n');
    const result: string[] = [];
    for (let index = 0; index < urlItems.length; index += 1) {
      const url: string = urlItems[index].trim();
      if (url.length) {
        result.push(url);
      }
    }
    return result;
  } catch (error) {
    return [];
  }
}

export function saveStoredSourceUrls(urls: string[]): void {
  if (rssPreferences === null) {
    return;
  }

  let rawText: string = '';
  for (let index = 0; index < urls.length; index += 1) {
    if (index > 0) {
      rawText += '\n';
    }
    rawText += urls[index];
  }

  try {
    rssPreferences.putSync(SOURCES_KEY, rawText);
    rssPreferences.flushSync();
  } catch (error) {
  }
}

export function loadStoredThemeMode(): string {
  if (rssPreferences === null) {
    return 'light';
  }

  try {
    const rawValue: preferences.ValueType = rssPreferences.getSync(THEME_KEY, 'light');
    return String(rawValue);
  } catch (error) {
    return 'light';
  }
}

export function saveStoredThemeMode(themeMode: string): void {
  if (rssPreferences === null) {
    return;
  }

  try {
    rssPreferences.putSync(THEME_KEY, themeMode);
    rssPreferences.flush().catch(() => {
    });
  } catch (error) {
  }
}

export function loadStoredAiApiKey(): string {
  if (rssPreferences === null) {
    return '';
  }

  try {
    const rawValue: preferences.ValueType = rssPreferences.getSync(AI_API_KEY, '');
    return String(rawValue);
  } catch (error) {
    return '';
  }
}

export function saveStoredAiApiKey(apiKey: string): void {
  if (rssPreferences === null) {
    return;
  }

  try {
    rssPreferences.putSync(AI_API_KEY, apiKey);
    rssPreferences.flushSync();
  } catch (error) {
  }
}

export function loadStoredAiModelConfigs(): AiModelConfig[] {
  const result: AiModelConfig[] = [];
  if (rssPreferences === null) {
    return result;
  }

  let migratedApiKey: string = '';
  try {
    const rawValue: preferences.ValueType = rssPreferences.getSync(AI_MODEL_CONFIGS_KEY, '');
    const rawText: string = String(rawValue);
    if (rawText.length > 0) {
      const rows: string[] = rawText.split('\n');
      for (let index = 0; index < rows.length; index += 1) {
        const row: string = rows[index].replace(/\r/g, '');
        if (!row.length) {
          continue;
        }

        if (!migratedApiKey.length) {
          migratedApiKey = extractLegacyAiModelApiKey(row);
        }

        const modelConfig: AiModelConfig | null = deserializeAiModelConfig(row);
        if (modelConfig !== null) {
          result.push(modelConfig);
        }
      }
    }
  } catch (error) {
  }

  const sharedApiKey: string = loadStoredAiApiKey().trim();
  if (!sharedApiKey.length && migratedApiKey.length > 0) {
    saveStoredAiApiKey(migratedApiKey);
  }

  if (result.length > 0) {
    return result;
  }

  const legacyApiKey: string = loadStoredAiApiKey().trim();
  if (!legacyApiKey.length) {
    return result;
  }

  const legacyConfig: AiModelConfig = new AiModelConfig();
  legacyConfig.id = DEFAULT_SILICONFLOW_MODEL_CONFIG_ID;
  legacyConfig.name = DEFAULT_SILICONFLOW_MODEL_NAME;
  legacyConfig.modelId = DEFAULT_SILICONFLOW_MODEL_ID;
  result.push(legacyConfig);
  return result;
}

export function saveStoredAiModelConfigs(configs: AiModelConfig[]): void {
  if (rssPreferences === null) {
    return;
  }

  let rawText: string = '';
  for (let index = 0; index < configs.length; index += 1) {
    if (index > 0) {
      rawText += '\n';
    }
    rawText += serializeAiModelConfig(configs[index]);
  }

  try {
    rssPreferences.putSync(AI_MODEL_CONFIGS_KEY, rawText);
    rssPreferences.flushSync();
  } catch (error) {
  }
}

export function loadStoredSelectedAiModelId(): string {
  if (rssPreferences === null) {
    return '';
  }

  try {
    const rawValue: preferences.ValueType = rssPreferences.getSync(AI_SELECTED_MODEL_ID_KEY, '');
    return String(rawValue).trim();
  } catch (error) {
    return '';
  }
}

export function saveStoredSelectedAiModelId(modelConfigId: string): void {
  if (rssPreferences === null) {
    return;
  }

  try {
    rssPreferences.putSync(AI_SELECTED_MODEL_ID_KEY, modelConfigId.trim());
    rssPreferences.flushSync();
  } catch (error) {
  }
}

export function loadStoredAiServiceMode(): string {
  if (rssPreferences === null) {
    return AI_SERVICE_MODE_PERSONAL;
  }

  try {
    const rawValue: preferences.ValueType = rssPreferences.getSync(AI_SERVICE_MODE_KEY, AI_SERVICE_MODE_PERSONAL);
    const mode: string = String(rawValue);
    return mode === AI_SERVICE_MODE_PLAN ? AI_SERVICE_MODE_PLAN : AI_SERVICE_MODE_PERSONAL;
  } catch (error) {
    return AI_SERVICE_MODE_PERSONAL;
  }
}

export function saveStoredAiServiceMode(mode: string): void {
  if (rssPreferences === null) {
    return;
  }

  try {
    rssPreferences.putSync(AI_SERVICE_MODE_KEY, mode === AI_SERVICE_MODE_PLAN ? AI_SERVICE_MODE_PLAN : AI_SERVICE_MODE_PERSONAL);
    rssPreferences.flushSync();
  } catch (error) {
  }
}

export class AiPlanAccount {
  token: string = '';
  email: string = '';
  expireAt: string = '';
  usedCount: number = 0;
  vip: boolean = false;
}

export function loadStoredAiPlanAccount(): AiPlanAccount {
  const account: AiPlanAccount = new AiPlanAccount();
  if (rssPreferences === null) {
    return account;
  }

  try {
    account.token = String(rssPreferences.getSync(AI_PLAN_TOKEN_KEY, ''));
    account.email = String(rssPreferences.getSync(AI_PLAN_EMAIL_KEY, ''));
    account.expireAt = String(rssPreferences.getSync(AI_PLAN_EXPIRE_AT_KEY, ''));
    account.usedCount = Number(rssPreferences.getSync(AI_PLAN_USED_COUNT_KEY, 0));
    account.vip = String(rssPreferences.getSync(AI_PLAN_VIP_KEY, 'false')) === 'true';
  } catch (error) {
  }
  return account;
}

export function saveStoredAiPlanAccount(account: AiPlanAccount): void {
  if (rssPreferences === null) {
    return;
  }

  try {
    rssPreferences.putSync(AI_PLAN_TOKEN_KEY, account.token);
    rssPreferences.putSync(AI_PLAN_EMAIL_KEY, account.email);
    rssPreferences.putSync(AI_PLAN_EXPIRE_AT_KEY, account.expireAt);
    rssPreferences.putSync(AI_PLAN_USED_COUNT_KEY, account.usedCount);
    rssPreferences.putSync(AI_PLAN_VIP_KEY, account.vip ? 'true' : 'false');
    rssPreferences.flushSync();
  } catch (error) {
  }
}

export function clearStoredAiPlanAccount(): void {
  saveStoredAiPlanAccount(new AiPlanAccount());
}

export class ForumAccount {
  token: string = '';
  email: string = '';
  username: string = '';
  avatar: string = '';
}

export function loadStoredForumAccount(): ForumAccount {
  const account: ForumAccount = new ForumAccount();
  if (rssPreferences === null) {
    return account;
  }

  try {
    account.token = String(rssPreferences.getSync(FORUM_TOKEN_KEY, ''));
    account.email = String(rssPreferences.getSync(FORUM_EMAIL_KEY, ''));
    account.username = String(rssPreferences.getSync(FORUM_USERNAME_KEY, ''));
    account.avatar = String(rssPreferences.getSync(FORUM_AVATAR_KEY, ''));
  } catch (error) {
  }
  return account;
}

export function saveStoredForumAccount(account: ForumAccount): void {
  if (rssPreferences === null) {
    return;
  }

  try {
    rssPreferences.putSync(FORUM_TOKEN_KEY, account.token);
    rssPreferences.putSync(FORUM_EMAIL_KEY, account.email);
    rssPreferences.putSync(FORUM_USERNAME_KEY, account.username);
    rssPreferences.putSync(FORUM_AVATAR_KEY, account.avatar);
    rssPreferences.flushSync();
  } catch (error) {
  }
}

export function clearStoredForumAccount(): void {
  saveStoredForumAccount(new ForumAccount());
}

export function loadStoredActiveAiModelConfig(): AiModelConfig | null {
  const configs: AiModelConfig[] = loadStoredAiModelConfigs();
  if (configs.length === 0) {
    return null;
  }

  const selectedId: string = loadStoredSelectedAiModelId();
  if (selectedId.length > 0) {
    for (let index = 0; index < configs.length; index += 1) {
      if (configs[index].id === selectedId) {
        return configs[index];
      }
    }
  }

  return configs[0];
}

export function loadStoredAiTranslateLanguage(): string {
  if (rssPreferences === null) {
    return 'zh';
  }

  try {
    const rawValue: preferences.ValueType = rssPreferences.getSync(AI_TRANSLATE_LANGUAGE_KEY, 'zh');
    return String(rawValue);
  } catch (error) {
    return 'zh';
  }
}

export function saveStoredAiTranslateLanguage(language: string): void {
  if (rssPreferences === null) {
    return;
  }

  try {
    rssPreferences.putSync(AI_TRANSLATE_LANGUAGE_KEY, language);
    rssPreferences.flushSync();
  } catch (error) {
  }
}

export function loadStoredFavoriteTags(): FavoriteTag[] {
  const result: FavoriteTag[] = [];
  if (rssPreferences === null) {
    return result;
  }

  try {
    const rawValue: preferences.ValueType = rssPreferences.getSync(FAVORITE_TAGS_KEY, '');
    const rawText: string = String(rawValue);
    if (!rawText.length) {
      return result;
    }

    const rows: string[] = rawText.split('\n');
    for (let index = 0; index < rows.length; index += 1) {
      const row: string = rows[index].replace(/\r/g, '');
      if (!row.length) {
        continue;
      }

      const tag: FavoriteTag | null = deserializeFavoriteTag(row);
      if (tag !== null) {
        result.push(tag);
      }
    }
  } catch (error) {
  }

  return result;
}

export function saveStoredFavoriteTags(tags: FavoriteTag[]): void {
  if (rssPreferences === null) {
    return;
  }

  let rawText: string = '';
  for (let index = 0; index < tags.length; index += 1) {
    if (index > 0) {
      rawText += '\n';
    }
    rawText += serializeFavoriteTag(tags[index]);
  }

  try {
    rssPreferences.putSync(FAVORITE_TAGS_KEY, rawText);
    rssPreferences.flushSync();
  } catch (error) {
  }
}

export function loadStoredFavoriteArticles(): FavoriteArticleRecord[] {
  const result: FavoriteArticleRecord[] = [];
  if (rssPreferences === null) {
    return result;
  }

  try {
    const rawValue: preferences.ValueType = rssPreferences.getSync(FAVORITES_KEY, '');
    const rawText: string = String(rawValue);
    if (!rawText.length) {
      return result;
    }

    const rows: string[] = rawText.split('\n');
    for (let index = 0; index < rows.length; index += 1) {
      const row: string = rows[index].replace(/\r/g, '');
      if (!row.length) {
        continue;
      }

      const articleRecord: FavoriteArticleRecord | null = deserializeFavoriteArticle(row);
      if (articleRecord !== null) {
        result.push(articleRecord);
      }
    }
  } catch (error) {
  }

  return result;
}

export function saveStoredFavoriteArticles(articles: FavoriteArticleRecord[]): void {
  if (rssPreferences === null) {
    return;
  }

  let rawText: string = '';
  for (let index = 0; index < articles.length; index += 1) {
    if (index > 0) {
      rawText += '\n';
    }
    rawText += serializeFavoriteArticleRecord(articles[index]);
  }

  try {
    rssPreferences.putSync(FAVORITES_KEY, rawText);
    rssPreferences.flushSync();
  } catch (error) {
  }
}

function serializeFavoriteArticleRecord(record: FavoriteArticleRecord): string {
  const article: ArticleItem = record.article;
  const fields: string[] = [
    article.id,
    article.sourceId,
    article.sourceTitle,
    article.title,
    article.link,
    article.summary,
    article.publishedAt,
    `${article.publishedAtMs}`,
    article.imageUrl,
    record.tagId
  ];

  let rawText: string = '';
  for (let index = 0; index < fields.length; index += 1) {
    if (index > 0) {
      rawText += '\t';
    }
    rawText += encodeField(fields[index]);
  }
  return rawText;
}

function deserializeFavoriteArticle(rawText: string): FavoriteArticleRecord | null {
  const fields: string[] = rawText.split('\t');
  if (fields.length < 9) {
    return null;
  }

  const article: ArticleItem = new ArticleItem();
  article.id = decodeField(fields[0]);
  article.sourceId = decodeField(fields[1]);
  article.sourceTitle = decodeField(fields[2]);
  article.title = decodeField(fields[3]);
  article.link = decodeField(fields[4]);
  article.summary = decodeField(fields[5]);
  article.publishedAt = decodeField(fields[6]);
  article.publishedAtMs = Number.parseInt(decodeField(fields[7]), 10);
  if (Number.isNaN(article.publishedAtMs)) {
    article.publishedAtMs = 0;
  }
  article.imageUrl = decodeField(fields[8]);

  const record: FavoriteArticleRecord = new FavoriteArticleRecord();
  record.article = article;
  if (fields.length >= 10) {
    const tagId: string = decodeField(fields[9]).trim();
    record.tagId = tagId.length > 0 ? tagId : FAVORITE_TAG_DEFAULT_ID;
  } else {
    record.tagId = FAVORITE_TAG_DEFAULT_ID;
  }
  return record;
}

function serializeFavoriteTag(tag: FavoriteTag): string {
  return `${encodeField(tag.id)}\t${encodeField(tag.name)}`;
}

function deserializeFavoriteTag(rawText: string): FavoriteTag | null {
  const fields: string[] = rawText.split('\t');
  if (fields.length < 2) {
    return null;
  }

  const tag: FavoriteTag = new FavoriteTag();
  tag.id = decodeField(fields[0]).trim();
  tag.name = decodeField(fields[1]).trim();
  if (!tag.id.length || !tag.name.length) {
    return null;
  }
  return tag;
}

function serializeAiModelConfig(modelConfig: AiModelConfig): string {
  return `${encodeField(modelConfig.id)}\t${encodeField(modelConfig.name)}\t${encodeField(modelConfig.modelId)}`;
}

function deserializeAiModelConfig(rawText: string): AiModelConfig | null {
  const fields: string[] = rawText.split('\t');
  if (fields.length < 3) {
    return null;
  }

  const modelConfig: AiModelConfig = new AiModelConfig();
  modelConfig.id = decodeField(fields[0]).trim();
  modelConfig.name = decodeField(fields[1]).trim();
  modelConfig.modelId = decodeField(fields[2]).trim();
  if (!modelConfig.id.length || !modelConfig.name.length || !modelConfig.modelId.length) {
    return null;
  }
  return modelConfig;
}

function extractLegacyAiModelApiKey(rawText: string): string {
  const fields: string[] = rawText.split('\t');
  if (fields.length < 4) {
    return '';
  }
  return decodeField(fields[3]).trim();
}

function encodeField(value: string): string {
  return value
    .replace(/%/g, '%25')
    .replace(/\t/g, '%09')
    .replace(/\n/g, '%0A')
    .replace(/\r/g, '%0D');
}

function decodeField(value: string): string {
  return value
    .replace(/%0D/g, '\r')
    .replace(/%0A/g, '\n')
    .replace(/%09/g, '\t')
    .replace(/%25/g, '%');
}
