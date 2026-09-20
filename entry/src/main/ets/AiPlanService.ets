import { http } from '@kit.NetworkKit';
import { AI_TRANSLATE_TO_ENGLISH, joinAiTranslatedChunks, splitTextForAiTranslation } from './AiSummaryService';
import { ArticleItem } from './RssService';
import { parseJsonObject } from './JsonUtils';

const AI_PLAN_API_BASE_URL: string = 'http://149.104.21.123:3000';

export class AiPlanUser {
  email: string = '';
  plan: string = '';
  expireAt: string = '';
  usedCount: number = 0;
  vip: boolean = false;
}

export class AiPlanAuthResult {
  token: string = '';
  user: AiPlanUser = new AiPlanUser();
}

export class AiPlanTextResult {
  text: string = '';
  usedCount: number = 0;
}

class AiPlanAuthResponse {
  token: string = '';
  user?: AiPlanUser;
}

class AiPlanActivateResponse extends AiPlanUser {
  user?: AiPlanUser;
}

class AiPlanSummaryResponse {
  summary: string = '';
  usedCount: number = 0;
}

class AiPlanTranslateResponse {
  translation: string = '';
  usedCount: number = 0;
}

class AiPlanErrorResponse {
  error: string = '';
}

class AiPlanRequestHeader {
  'Content-Type': string = 'application/json';
  Authorization?: string;
}

class AiPlanGetRequestOptions {
  method: http.RequestMethod = http.RequestMethod.GET;
  expectDataType: http.HttpDataType = http.HttpDataType.STRING;
  connectTimeout: number = 12000;
  readTimeout: number = 240000;
  header: AiPlanRequestHeader = new AiPlanRequestHeader();
}

class AiPlanPostRequestOptions {
  method: http.RequestMethod = http.RequestMethod.POST;
  expectDataType: http.HttpDataType = http.HttpDataType.STRING;
  connectTimeout: number = 12000;
  readTimeout: number = 240000;
  header: AiPlanRequestHeader = new AiPlanRequestHeader();
  extraData: string = '';
}

export async function registerAiPlanAccount(email: string, password: string): Promise<AiPlanAuthResult> {
  return parseAuthResult(await requestPlanApi('/api/auth/register', 'POST', '', buildAuthBody(email, password)));
}

export async function loginAiPlanAccount(email: string, password: string): Promise<AiPlanAuthResult> {
  return parseAuthResult(await requestPlanApi('/api/auth/login', 'POST', '', buildAuthBody(email, password)));
}

export async function loadAiPlanStatus(token: string): Promise<AiPlanUser> {
  return parsePlanUser(parseJsonObject<AiPlanUser>(await requestPlanApi('/api/plan/status', 'GET', token, ''), new AiPlanUser()));
}

export async function activateAiPlan(token: string): Promise<AiPlanUser> {
  const data: AiPlanActivateResponse = parseJsonObject<AiPlanActivateResponse>(
    await requestPlanApi('/api/plan/activate', 'POST', token, ''),
    new AiPlanActivateResponse()
  );
  return parsePlanUser(data.user ? data.user : data);
}

export async function summarizeArticleByPlanWithUsage(token: string, article: ArticleItem, preparedContent: string): Promise<AiPlanTextResult> {
  const data: AiPlanSummaryResponse = parseJsonObject<AiPlanSummaryResponse>(
    await requestPlanApi('/api/ai/summary', 'POST', token, buildSummaryBody(article, preparedContent)),
    new AiPlanSummaryResponse()
  );
  const result: AiPlanTextResult = new AiPlanTextResult();
  result.text = data.summary;
  result.usedCount = data.usedCount;
  if (!result.text.length) {
    throw new Error('套餐 AI 总结返回为空');
  }
  return result;
}

export async function translateArticleByPlanWithUsage(token: string, article: ArticleItem, targetLanguage: string, preparedContent: string): Promise<AiPlanTextResult> {
  const result: AiPlanTextResult = new AiPlanTextResult();
  const content: string = preparedContent.length > 0 ? preparedContent : article.summary;
  const chunks: string[] = splitTextForAiTranslation(content);
  if (chunks.length === 0) {
    throw new Error('套餐 AI 翻译内容为空');
  }

  const translatedChunks: string[] = [];
  for (let index = 0; index < chunks.length; index += 1) {
    const data: AiPlanTranslateResponse = parseJsonObject<AiPlanTranslateResponse>(
      await requestPlanApi('/api/ai/translate', 'POST', token, buildTranslateBody(article, targetLanguage, chunks[index])),
      new AiPlanTranslateResponse()
    );
    const translatedChunk: string = data.translation;
    if (!translatedChunk.length) {
      throw new Error(`套餐 AI 翻译第 ${index + 1}/${chunks.length} 段返回为空`);
    }
    translatedChunks.push(translatedChunk);
    result.usedCount = data.usedCount;
  }

  result.text = joinAiTranslatedChunks(translatedChunks);
  if (!result.text.length) {
    throw new Error('套餐 AI 翻译返回为空');
  }
  return result;
}

function buildAuthBody(email: string, password: string): string {
  return '{' +
    '"email":"' + escapeJson(email.trim()) + '",' +
    '"password":"' + escapeJson(password) + '"' +
    '}';
}

function buildSummaryBody(article: ArticleItem, preparedContent: string): string {
  return '{' +
    '"title":"' + escapeJson(article.title) + '",' +
    '"content":"' + escapeJson(preparedContent.length > 0 ? preparedContent : article.summary) + '"' +
    '}';
}

function buildTranslateBody(article: ArticleItem, targetLanguage: string, preparedContent: string): string {
  const languageLabel: string = targetLanguage === AI_TRANSLATE_TO_ENGLISH ? '英文' : '中文';
  return '{' +
    '"content":"' + escapeJson(preparedContent.length > 0 ? preparedContent : article.summary) + '",' +
    '"language":"' + escapeJson(languageLabel) + '"' +
    '}';
}

function requestPlanApi(path: string, method: string, token: string, body: string): Promise<string> {
  const client = http.createHttp();
  const normalizedToken: string = token.trim();
  const header: AiPlanRequestHeader = new AiPlanRequestHeader();
  if (normalizedToken.length > 0) {
    header.Authorization = `Bearer ${normalizedToken}`;
  }

  if (method === 'GET') {
    const options: AiPlanGetRequestOptions = new AiPlanGetRequestOptions();
    options.header = header;
    return client.request(`${AI_PLAN_API_BASE_URL}${path}`, options).then((response: http.HttpResponse) => {
      try {
        return parsePlanApiResponse(response);
      } finally {
        client.destroy();
      }
    }).catch((error: Error) => {
      client.destroy();
      throw error;
    });
  }

  const options: AiPlanPostRequestOptions = new AiPlanPostRequestOptions();
  options.header = header;
  options.extraData = body.length > 0 ? body : '{}';
  return client.request(`${AI_PLAN_API_BASE_URL}${path}`, options).then((response: http.HttpResponse) => {
    try {
      return parsePlanApiResponse(response);
    } finally {
      client.destroy();
    }
  }).catch((error: Error) => {
    client.destroy();
    throw error;
  });
}

function parsePlanApiResponse(response: http.HttpResponse): string {
  const rawText: string = String(response.result ?? '');
  if (response.responseCode < 200 || response.responseCode >= 300) {
    const detail: string = parseJsonObject<AiPlanErrorResponse>(rawText, new AiPlanErrorResponse()).error;
    throw new Error(detail.length > 0 ? detail : `服务器请求失败（${response.responseCode}）`);
  }
  return rawText;
}

function parseAuthResult(rawText: string): AiPlanAuthResult {
  const data: AiPlanAuthResponse = parseJsonObject<AiPlanAuthResponse>(rawText, new AiPlanAuthResponse());
  const result: AiPlanAuthResult = new AiPlanAuthResult();
  result.token = data.token;
  result.user = parsePlanUser(data.user ? data.user : new AiPlanUser());
  if (!result.token.length) {
    throw new Error('登录结果缺少 token');
  }
  return result;
}

function parsePlanUser(data: AiPlanUser): AiPlanUser {
  const user: AiPlanUser = new AiPlanUser();
  user.email = data.email || '';
  user.plan = data.plan || '';
  user.expireAt = data.expireAt || '';
  user.usedCount = data.usedCount || 0;
  user.vip = data.vip || isActiveMonthlyPlan(user.plan, user.expireAt);
  return user;
}

function isActiveMonthlyPlan(plan: string, expireAt: string): boolean {
  if (plan !== 'monthly' || !expireAt.length) {
    return false;
  }
  const expireDate: Date = new Date(expireAt);
  if (Number.isNaN(expireDate.getTime())) {
    return false;
  }
  return expireDate.getTime() > Date.now();
}

function escapeJson(value: string): string {
  return value
    .replace(/\\/g, '\\\\')
    .replace(/"/g, '\\"')
    .replace(/\n/g, '\\n')
    .replace(/\r/g, '\\r')
    .replace(/\t/g, '\\t');
}
