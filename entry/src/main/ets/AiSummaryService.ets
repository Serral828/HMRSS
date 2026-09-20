import { http } from '@kit.NetworkKit';
import { AiModelConfig } from './AiModelConfig';
import { parseJsonObject } from './JsonUtils';
import { ArticleItem } from './RssService';

const SILICONFLOW_CHAT_COMPLETIONS_ENDPOINT: string = 'https://api.siliconflow.cn/v1/chat/completions';
const MAX_SUMMARY_ARTICLE_TEXT_LENGTH: number = 6000;
const MAX_TRANSLATION_ARTICLE_TEXT_LENGTH: number = 0;
const TRANSLATION_SINGLE_REQUEST_CHAR_LIMIT: number = 8000;
const TRANSLATION_CHUNK_CHAR_LIMIT: number = 6000;
const TRANSLATION_CHUNK_SEARCH_WINDOW: number = 1000;
const TRANSLATION_CHUNK_CONCURRENCY: number = 2;
const TRANSLATION_MAX_TOKENS: number = 8192;
const AI_CACHE_LIMIT: number = 24;
export const AI_TRANSLATE_TO_CHINESE: string = 'zh';
export const AI_TRANSLATE_TO_ENGLISH: string = 'en';

class AiTextCacheEntry {
  key: string = '';
  value: string = '';
}

class AiPendingRequestEntry {
  key: string = '';
  promise: Promise<string> | null = null;
}

class AiContentBlock {
  text: string = '';
}

class AiMessage {
  content: string | AiContentBlock[] = '';
}

class AiChoice {
  message: AiMessage = new AiMessage();
}

class AiCompletionResponse {
  choices: AiChoice[] = [];
  content: string | AiContentBlock[] = '';
}

class AiErrorDetail {
  message: string = '';
}

class AiErrorResponse {
  error: string | AiErrorDetail = '';
}

const summaryCacheEntries: AiTextCacheEntry[] = [];
const translationCacheEntries: AiTextCacheEntry[] = [];
const summaryPendingEntries: AiPendingRequestEntry[] = [];
const translationPendingEntries: AiPendingRequestEntry[] = [];

export function clearAiServiceCache(): void {
  summaryCacheEntries.splice(0, summaryCacheEntries.length);
  translationCacheEntries.splice(0, translationCacheEntries.length);
  summaryPendingEntries.splice(0, summaryPendingEntries.length);
  translationPendingEntries.splice(0, translationPendingEntries.length);
}

export async function summarizeArticle(article: ArticleItem, modelConfig: AiModelConfig | null, apiKey: string, preparedContent: string = ''): Promise<string> {
  const activeModelConfig: AiModelConfig = ensureActiveModelConfig(modelConfig);
  const normalizedApiKey: string = ensureApiKey(apiKey);
  const articleContent: string = await buildSummaryArticleContent(article, preparedContent);
  const cacheKey: string = buildAiCacheKey('summary', article, articleContent, activeModelConfig.modelId);
  const cachedText: string = getCachedAiText(summaryCacheEntries, cacheKey);
  if (cachedText.length > 0) {
    return cachedText;
  }

  const pendingSummary: Promise<string> | null = getPendingAiRequest(summaryPendingEntries, cacheKey);
  if (pendingSummary !== null) {
    return pendingSummary;
  }

  const requestBody: string = buildSummaryRequest(activeModelConfig.modelId, article, articleContent);
  const requestPromise: Promise<string> = requestCompletion(normalizedApiKey, requestBody)
    .then((result: string) => {
      saveCachedAiText(summaryCacheEntries, cacheKey, result);
      return result;
    })
    .finally(() => {
      clearPendingAiRequest(summaryPendingEntries, cacheKey);
    });

  savePendingAiRequest(summaryPendingEntries, cacheKey, requestPromise);
  return requestPromise;
}

export async function translateArticle(article: ArticleItem, modelConfig: AiModelConfig | null, apiKey: string, targetLanguage: string, preparedContent: string = ''): Promise<string> {
  const activeModelConfig: AiModelConfig = ensureActiveModelConfig(modelConfig);
  const normalizedApiKey: string = ensureApiKey(apiKey);
  const articleContent: string = await buildTranslationArticleContent(article, preparedContent);
  const cacheKey: string = buildAiCacheKey('translation', article, articleContent, `${activeModelConfig.modelId}|${targetLanguage}`);
  const cachedText: string = getCachedAiText(translationCacheEntries, cacheKey);
  if (cachedText.length > 0) {
    return cachedText;
  }

  const pendingTranslation: Promise<string> | null = getPendingAiRequest(translationPendingEntries, cacheKey);
  if (pendingTranslation !== null) {
    return pendingTranslation;
  }

  const requestPromise: Promise<string> = translateArticleInChunks(
    normalizedApiKey,
    activeModelConfig.modelId,
    article,
    articleContent,
    targetLanguage
  ).then((result: string) => {
      saveCachedAiText(translationCacheEntries, cacheKey, result);
      return result;
    })
    .finally(() => {
      clearPendingAiRequest(translationPendingEntries, cacheKey);
    });

  savePendingAiRequest(translationPendingEntries, cacheKey, requestPromise);
  return requestPromise;
}

export function splitTextForAiTranslation(articleContent: string): string[] {
  return splitTranslationContent(articleContent);
}

export function joinAiTranslatedChunks(chunks: string[]): string {
  return joinTranslatedChunks(chunks);
}

async function buildSummaryArticleContent(article: ArticleItem, preparedContent: string): Promise<string> {
  return buildArticleContent(article, preparedContent, MAX_SUMMARY_ARTICLE_TEXT_LENGTH);
}

async function buildTranslationArticleContent(article: ArticleItem, preparedContent: string): Promise<string> {
  return buildArticleContent(article, preparedContent, MAX_TRANSLATION_ARTICLE_TEXT_LENGTH);
}

function ensureApiKey(apiKey: string): string {
  const normalizedApiKey: string = apiKey.trim();
  if (!normalizedApiKey.length) {
    throw new Error('请先在设置页填写 SiliconFlow API Key');
  }
  return normalizedApiKey;
}

function ensureActiveModelConfig(modelConfig: AiModelConfig | null): AiModelConfig {
  if (modelConfig === null) {
    throw new Error('请先在设置页新增并选择一个 SiliconFlow 模型');
  }

  const normalized: AiModelConfig = new AiModelConfig();
  normalized.id = modelConfig.id.trim();
  normalized.name = modelConfig.name.trim();
  normalized.modelId = modelConfig.modelId.trim();
  if (!normalized.modelId.length) {
    throw new Error('当前模型配置缺少模型 ID');
  }
  return normalized;
}

async function buildArticleContent(article: ArticleItem, preparedContent: string, maxLength: number): Promise<string> {
  const normalizedPreparedContent: string = preparedContent.trim();
  if (normalizedPreparedContent.length > 0) {
    return trimToLength(normalizedPreparedContent, maxLength);
  }

  let textContent: string = article.summary;
  try {
    const html: string = await requestText(article.link);
    const extracted: string = extractReadableText(html, maxLength);
    if (extracted.length > textContent.length) {
      textContent = extracted;
    }
  } catch (error) {
  }

  if (!textContent.trim().length) {
    textContent = `${article.title}\n${article.summary}`;
  }
  return trimToLength(textContent, maxLength);
}

function buildAiCacheKey(kind: string, article: ArticleItem, articleContent: string, extra: string): string {
  const articleKey: string = article.id.trim().length > 0 ? article.id.trim() : article.link.trim();
  return `${kind}|${articleKey}|${extra}|${hashText(articleContent)}`;
}

function hashText(value: string): string {
  let hash: number = 0;
  for (let index = 0; index < value.length; index += 1) {
    hash = (hash * 31 + value.charCodeAt(index)) % 2147483647;
  }
  return `${value.length}_${hash}`;
}

function getCachedAiText(entries: AiTextCacheEntry[], cacheKey: string): string {
  for (let index = 0; index < entries.length; index += 1) {
    if (entries[index].key === cacheKey) {
      return entries[index].value;
    }
  }
  return '';
}

function saveCachedAiText(entries: AiTextCacheEntry[], cacheKey: string, value: string): void {
  for (let index = 0; index < entries.length; index += 1) {
    if (entries[index].key === cacheKey) {
      entries.splice(index, 1);
      break;
    }
  }

  const entry: AiTextCacheEntry = new AiTextCacheEntry();
  entry.key = cacheKey;
  entry.value = value;
  entries.unshift(entry);

  while (entries.length > AI_CACHE_LIMIT) {
    entries.pop();
  }
}

function getPendingAiRequest(entries: AiPendingRequestEntry[], cacheKey: string): Promise<string> | null {
  for (let index = 0; index < entries.length; index += 1) {
    if (entries[index].key === cacheKey) {
      return entries[index].promise;
    }
  }
  return null;
}

function savePendingAiRequest(entries: AiPendingRequestEntry[], cacheKey: string, promise: Promise<string>): void {
  clearPendingAiRequest(entries, cacheKey);
  const entry: AiPendingRequestEntry = new AiPendingRequestEntry();
  entry.key = cacheKey;
  entry.promise = promise;
  entries.unshift(entry);
}

function clearPendingAiRequest(entries: AiPendingRequestEntry[], cacheKey: string): void {
  for (let index = 0; index < entries.length; index += 1) {
    if (entries[index].key === cacheKey) {
      entries.splice(index, 1);
      return;
    }
  }
}

function requestText(url: string): Promise<string> {
  const client = http.createHttp();
  return client.request(url, {
    method: http.RequestMethod.GET,
    expectDataType: http.HttpDataType.STRING,
    connectTimeout: 12000,
    readTimeout: 20000,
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

function requestCompletion(apiKey: string, body: string): Promise<string> {
  const client = http.createHttp();
  return client.request(SILICONFLOW_CHAT_COMPLETIONS_ENDPOINT, {
    method: http.RequestMethod.POST,
    expectDataType: http.HttpDataType.STRING,
    connectTimeout: 15000,
    readTimeout: 240000,
    header: {
      'Content-Type': 'application/json',
      Authorization: `Bearer ${apiKey}`
    },
    extraData: body
  }).then((response: http.HttpResponse) => {
    try {
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error(buildRequestError(response.responseCode, String(response.result ?? '')));
      }

      const rawText: string = String(response.result ?? '');
      const completionText: string = extractCompletionText(rawText);
      if (!completionText.length) {
        throw new Error('AI 服务返回为空');
      }
      return completionText;
    } finally {
      client.destroy();
    }
  }).catch((error: Error) => {
    client.destroy();
    throw error;
  });
}

async function translateArticleInChunks(
  apiKey: string,
  modelId: string,
  article: ArticleItem,
  articleContent: string,
  targetLanguage: string
): Promise<string> {
  const chunks: string[] = buildTranslationChunks(articleContent);
  if (chunks.length === 0) {
    return '';
  }

  const translatedChunks: string[] = [];
  for (let index = 0; index < chunks.length; index += 1) {
    translatedChunks.push('');
  }

  let startIndex: number = 0;
  while (startIndex < chunks.length) {
    const currentTasks: Promise<void>[] = [];
    let batchCount: number = 0;
    while (startIndex + batchCount < chunks.length && batchCount < TRANSLATION_CHUNK_CONCURRENCY) {
      const currentIndex: number = startIndex + batchCount;
      const task: Promise<void> = requestCompletion(
        apiKey,
        buildTranslationRequest(
          modelId,
          article,
          chunks[currentIndex],
          targetLanguage,
          currentIndex + 1,
          chunks.length
        )
      ).then((chunkText: string) => {
        translatedChunks[currentIndex] = chunkText.trim();
      });
      currentTasks.push(task);
      batchCount += 1;
    }

    await Promise.all(currentTasks);
    startIndex += batchCount;
  }

  return joinTranslatedChunks(translatedChunks);
}

function buildTranslationChunks(articleContent: string): string[] {
  const normalized: string = articleContent.replace(/\r/g, '').trim();
  const result: string[] = [];
  if (!normalized.length) {
    return result;
  }

  if (normalized.length <= TRANSLATION_SINGLE_REQUEST_CHAR_LIMIT) {
    result.push(normalized);
    return result;
  }

  return splitTranslationContent(normalized);
}

function buildRequestError(statusCode: number, responseText: string): string {
  if (statusCode === 401) {
    const detail: string = extractErrorMessage(responseText);
    if (detail.length) {
      return `AI 服务鉴权失败（401）：${detail}`;
    }
    return 'AI 服务鉴权失败（401），请确认填写的是有效的 SiliconFlow API Key';
  }

  const detail: string = extractErrorMessage(responseText);
  if (detail.length) {
    return `AI 服务请求失败（${statusCode}）：${detail}`;
  }
  return `AI 服务请求失败（${statusCode}）`;
}

function buildSummaryRequest(modelId: string, article: ArticleItem, articleContent: string): string {
  const prompt: string = `请用中文总结下面这篇文章，要求：
1. 用 3-5 条要点概括核心内容
2. 最后补一段 1-2 句的简短结论
3. 不要编造原文没有的信息

文章标题：${article.title}
文章来源：${article.sourceTitle}
发布时间：${article.publishedAt}
文章正文：
${articleContent}`;

  return '{' +
    '"model":"' + escapeJson(modelId) + '",' +
    '"messages":[' +
    '{"role":"system","content":"你是一个严谨的中文文章总结助手。输出简洁、清晰，避免使用 Markdown 标题或代码块。"},' +
    '{"role":"user","content":"' + escapeJson(prompt) + '"}' +
    '],' +
    '"stream":false,' +
    '"max_tokens":1200,' +
    '"temperature":0.3' +
    '}';
}

function buildTranslationRequest(
  modelId: string,
  article: ArticleItem,
  articleContent: string,
  targetLanguage: string,
  chunkIndex: number,
  totalChunks: number
): string {
  const languageLabel: string = targetLanguage === AI_TRANSLATE_TO_ENGLISH ? '英文' : '中文';
  const prompt: string = `请将下面这部分文章内容完整翻译成${languageLabel}，这是全文的第 ${chunkIndex}/${totalChunks} 段，要求：
1. 只输出这一段的翻译结果，不要额外解释
2. 不要省略，不要总结，不要补充
3. 尽量保持原文的换行和结构
4. 遇到专有名词时优先保持准确

文章标题：${article.title}
文章来源：${article.sourceTitle}
发布时间：${article.publishedAt}
当前片段正文：
${articleContent}`;

  return '{' +
    '"model":"' + escapeJson(modelId) + '",' +
    '"messages":[' +
    '{"role":"system","content":"你是一个严谨的文章翻译助手。只输出干净的翻译正文，不要使用 Markdown 标题或代码块。"},' +
    '{"role":"user","content":"' + escapeJson(prompt) + '"}' +
    '],' +
    '"stream":false,' +
    '"enable_thinking":false,' +
    '"max_tokens":' + `${TRANSLATION_MAX_TOKENS}` + ',' +
    '"temperature":0.2' +
    '}';
}

function extractReadableText(html: string, maxLength: number): string {
  let text: string = html;
  text = text.replace(/<script[\s\S]*?<\/script>/gi, ' ');
  text = text.replace(/<style[\s\S]*?<\/style>/gi, ' ');
  text = text.replace(/<noscript[\s\S]*?<\/noscript>/gi, ' ');
  text = text.replace(/<[^>]+>/g, ' ');
  text = decodeHtml(text);
  text = text.replace(/\s+/g, ' ').trim();
  return trimToLength(text, maxLength);
}

function splitTranslationContent(articleContent: string): string[] {
  const normalized: string = articleContent.replace(/\r/g, '').trim();
  const result: string[] = [];
  if (!normalized.length) {
    return result;
  }

  let start: number = 0;
  while (start < normalized.length) {
    const remainingLength: number = normalized.length - start;
    if (remainingLength <= TRANSLATION_CHUNK_CHAR_LIMIT) {
      const finalChunk: string = normalized.slice(start).trim();
      if (finalChunk.length > 0) {
        result.push(finalChunk);
      }
      break;
    }

    const end: number = findTranslationChunkEnd(normalized, start);
    const chunkText: string = normalized.slice(start, end).trim();
    if (chunkText.length > 0) {
      result.push(chunkText);
    }

    start = end;
    while (start < normalized.length && isWhitespaceCharacter(normalized.charAt(start))) {
      start += 1;
    }
  }

  return result;
}

function joinTranslatedChunks(chunks: string[]): string {
  let translatedText: string = '';
  for (let index = 0; index < chunks.length; index += 1) {
    const chunkText: string = chunks[index].trim();
    if (!chunkText.length) {
      continue;
    }

    if (translatedText.length > 0) {
      translatedText += '\n\n';
    }
    translatedText += chunkText;
  }
  return translatedText.trim();
}

function findTranslationChunkEnd(text: string, start: number): number {
  const preferredEnd: number = Math.min(text.length, start + TRANSLATION_CHUNK_CHAR_LIMIT);
  if (preferredEnd >= text.length) {
    return text.length;
  }

  const minimumEnd: number = Math.max(start + 1, preferredEnd - TRANSLATION_CHUNK_SEARCH_WINDOW);
  const doubleLineBreakEnd: number = findChunkBoundaryByPattern(text, preferredEnd, minimumEnd, '\n\n');
  if (doubleLineBreakEnd > start) {
    return doubleLineBreakEnd;
  }

  const punctuationEnd: number = findChunkBoundaryByChars(text, preferredEnd, minimumEnd, '。！？；.!?;');
  if (punctuationEnd > start) {
    return punctuationEnd;
  }

  const lineBreakEnd: number = findChunkBoundaryByChars(text, preferredEnd, minimumEnd, '\n');
  if (lineBreakEnd > start) {
    return lineBreakEnd;
  }

  const blankEnd: number = findChunkBoundaryByChars(text, preferredEnd, minimumEnd, ' ');
  if (blankEnd > start) {
    return blankEnd;
  }

  return preferredEnd;
}

function findChunkBoundaryByPattern(text: string, preferredEnd: number, minimumEnd: number, pattern: string): number {
  const patternLength: number = pattern.length;
  let index: number = preferredEnd;
  while (index >= minimumEnd + patternLength) {
    if (text.slice(index - patternLength, index) === pattern) {
      return index;
    }
    index -= 1;
  }
  return -1;
}

function findChunkBoundaryByChars(text: string, preferredEnd: number, minimumEnd: number, chars: string): number {
  let index: number = preferredEnd;
  while (index > minimumEnd) {
    const currentChar: string = text.charAt(index - 1);
    if (chars.indexOf(currentChar) >= 0) {
      return index;
    }
    index -= 1;
  }
  return -1;
}

function isWhitespaceCharacter(value: string): boolean {
  return value === ' ' || value === '\n' || value === '\t';
}

function extractCompletionText(rawText: string): string {
  const data: AiCompletionResponse = parseJsonObject<AiCompletionResponse>(rawText, new AiCompletionResponse());
  if (data.choices.length > 0) {
    const messageText: string = getCompletionContentText(data.choices[0].message.content);
    if (messageText.length > 0) {
      return messageText;
    }
  }

  return getCompletionContentText(data.content);
}

function extractErrorMessage(rawText: string): string {
  const data: AiErrorResponse = parseJsonObject<AiErrorResponse>(rawText, new AiErrorResponse());
  if (typeof data.error === 'string') {
    return data.error.trim();
  }
  return data.error.message.trim();
}

function getCompletionContentText(content: string | AiContentBlock[]): string {
  if (typeof content === 'string') {
    return content.trim();
  }

  let result: string = '';
  for (let index = 0; index < content.length; index += 1) {
    const text: string = content[index].text.trim();
    if (!text.length) {
      continue;
    }
    if (result.length > 0) {
      result += '\n\n';
    }
    result += text;
  }
  return result.trim();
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

function trimToLength(value: string, maxLength: number): string {
  if (maxLength <= 0) {
    return value;
  }
  if (value.length <= maxLength) {
    return value;
  }
  return value.slice(0, maxLength);
}

function escapeJson(value: string): string {
  return value
    .replace(/\\/g, '\\\\')
    .replace(/"/g, '\\"')
    .replace(/\n/g, '\\n')
    .replace(/\r/g, '')
    .replace(/\t/g, ' ');
}
