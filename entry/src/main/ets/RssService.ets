import { xml, util } from '@kit.ArkTS';
import { http } from '@kit.NetworkKit';

// 网络请求策略常量：默认策略（单源导入/刷新，超时较长、可重试一次）
const RSS_CONNECT_TIMEOUT_MS: number = 12000;
const RSS_READ_TIMEOUT_MS: number = 18000;
const RSS_MAX_RETRY_COUNT: number = 1;
// 快速策略（批量刷新，短超时、不重试，慢源不阻塞整体）
const RSS_FAST_CONNECT_TIMEOUT_MS: number = 5000;
const RSS_FAST_READ_TIMEOUT_MS: number = 9000;
const RSS_FAST_MAX_RETRY_COUNT: number = 0;

// 请求策略配置类
class RssRequestPolicy {
  connectTimeoutMs: number = RSS_CONNECT_TIMEOUT_MS;
  readTimeoutMs: number = RSS_READ_TIMEOUT_MS;
  maxRetryCount: number = RSS_MAX_RETRY_COUNT;
}

// RSS 订阅源数据模型
export class RssSource {
  id: string = '';
  url: string = '';
  title: string = '';
  description: string = '';
  articleCount: number = 0;
  lastFetchedAt: number = 0;
}

// 文章数据模型
export class ArticleItem {
  id: string = '';
  sourceId: string = '';
  sourceTitle: string = '';
  title: string = '';
  link: string = '';
  summary: string = '';
  publishedAt: string = '';
  publishedAtMs: number = 0;
  imageUrl: string = '';
}

// 源抓取结果（源信息 + 文章列表）
export class FeedLoadResult {
  source: RssSource = new RssSource();
  articles: ArticleItem[] = [];
}

// 使用默认策略抓取并解析 RSS/Atom 源
export async function fetchFeed(url: string): Promise<FeedLoadResult> {
  return fetchFeedWithPolicy(url, buildDefaultRequestPolicy());
}

// 使用快速策略抓取并解析（用于批量刷新，慢源不阻塞）
export async function fetchFeedFast(url: string): Promise<FeedLoadResult> {
  return fetchFeedWithPolicy(url, buildFastRequestPolicy());
}

// 核心请求流程：URL 校验 → HTTP 获取 XML → 解析
async function fetchFeedWithPolicy(url: string, policy: RssRequestPolicy): Promise<FeedLoadResult> {
  const normalizedUrl: string = normalizeUrl(url);
  const xml: string = await requestTextWithRetry(normalizedUrl, policy);
  return parseFeed(normalizedUrl, xml);
}

function buildDefaultRequestPolicy(): RssRequestPolicy {
  const policy: RssRequestPolicy = new RssRequestPolicy();
  return policy;
}

function buildFastRequestPolicy(): RssRequestPolicy {
  const policy: RssRequestPolicy = new RssRequestPolicy();
  policy.connectTimeoutMs = RSS_FAST_CONNECT_TIMEOUT_MS;
  policy.readTimeoutMs = RSS_FAST_READ_TIMEOUT_MS;
  policy.maxRetryCount = RSS_FAST_MAX_RETRY_COUNT;
  return policy;
}

// HTTP 请求（含重试）：仅在超时/网络等可恢复错误时重试
async function requestTextWithRetry(url: string, policy: RssRequestPolicy): Promise<string> {
  let attempt: number = 0;
  let lastError: Error = new Error('RSS 请求失败');

  while (attempt <= policy.maxRetryCount) {
    try {
      return await requestText(url, policy);
    } catch (error) {
      lastError = error as Error;
      if (!shouldRetryRequest(lastError) || attempt >= policy.maxRetryCount) {
        throw buildFriendlyRequestError(lastError);
      }
    }
    attempt += 1;
  }

  throw buildFriendlyRequestError(lastError);
}

function requestText(url: string, policy: RssRequestPolicy): Promise<string> {
  const client = http.createHttp();
  return client.request(url, {
    method: http.RequestMethod.GET,
    expectDataType: http.HttpDataType.STRING,
    connectTimeout: policy.connectTimeoutMs,
    readTimeout: policy.readTimeoutMs,
    header: {
      Accept: 'application/rss+xml, application/atom+xml, application/xml, text/xml, */*',
      'User-Agent': 'HMRSS/1.0'
    }
  }).then((response: http.HttpResponse) => {
    try {
      if (response.responseCode < 200 || response.responseCode >= 300) {
        throw new Error(`RSS 请求失败（${response.responseCode}）`);
      }

      const result: string = String(response.result ?? '');
      if (!result.trim()) {
        throw new Error('RSS 返回内容为空');
      }

      return result;
    } finally {
      client.destroy();
    }
  }).catch((error: Error) => {
    client.destroy();
    throw error;
  });
}

// 判断错误是否可重试（超时/网络/连接类）
function shouldRetryRequest(error: Error): boolean {
  const message: string = `${error.message || ''}`.toLowerCase();
  return message.includes('timeout') ||
    message.includes('timed out') ||
    message.includes('socket') ||
    message.includes('network') ||
    message.includes('connect');
}

// 将原生错误转为中文友好提示
function buildFriendlyRequestError(error: Error): Error {
  const message: string = `${error.message || ''}`.toLowerCase();
  if (message.includes('timeout') || message.includes('timed out')) {
    return new Error('RSS 源响应超时，请稍后重试，或检查该订阅地址是否稳定可访问');
  }
  if (message.includes('network') || message.includes('socket') || message.includes('connect')) {
    return new Error('RSS 源连接失败，请检查网络或订阅地址是否可访问');
  }
  return error;
}

// XML 解析入口：XmlPullParser 优先，失败或零文章时降级为正则匹配
function parseFeed(url: string, xml: string): FeedLoadResult {
  const xmlResult: FeedLoadResult | null = tryParseFeedByXmlParser(url, xml);
  if (xmlResult && xmlResult.articles.length > 0) {
    return xmlResult;
  }
  return parseFeedByRegex(url, xml);
}

// 尝试用 XmlPullParser 解析，异常时返回 null 触发降级
function tryParseFeedByXmlParser(url: string, xml: string): FeedLoadResult | null {
  try {
    return parseFeedByXmlParser(url, xml);
  } catch (error) {
    return null;
  }
}

export function parseFeedXmlForTest(url: string, xml: string): FeedLoadResult {
  return parseFeedByXmlParser(url, xml);
}

export function parseFeedForTest(url: string, xml: string): FeedLoadResult {
  return parseFeed(url, xml);
}

// 正则降级解析：用正则匹配 item/entry 块，提取字段
function parseFeedByRegex(url: string, xml: string): FeedLoadResult {
  const payload: string = xml.replace(/\r/g, '');
  const isAtom: boolean = payload.includes('<feed') && !payload.includes('<channel');
  const sourceTitle: string = extractFeedTitle(payload, isAtom) || getHostName(url);
  const descriptionRaw: string = isAtom ? extractTagValue(payload, ['subtitle']) : extractTagValue(payload, ['description']);
  const sourceDescription: string = stripTags(decodeXml(descriptionRaw));
  const sourceId: string = makeId(url);
  const result: FeedLoadResult = new FeedLoadResult();
  const source: RssSource = new RssSource();

  source.id = sourceId;
  source.url = url;
  source.title = sourceTitle;
  source.description = sourceDescription;
  source.lastFetchedAt = Date.now();

  if (isAtom) {
    result.articles = parseAtomEntries(payload, sourceId, sourceTitle);
  } else {
    result.articles = parseRssItems(payload, sourceId, sourceTitle);
  }

  source.articleCount = result.articles.length;
  result.source = source;
  return result;
}

// XML DOM 节点属性
class XmlAttribute {
  name: string = '';
  localName: string = '';
  value: string = '';
}

// XML DOM 节点（含属性和子节点树）
class XmlNode {
  name: string = '';
  localName: string = '';
  text: string = '';
  attributes: XmlAttribute[] = [];
  children: XmlNode[] = [];
}

// XmlPullParser 回调中暂存属性的临时结构
class PendingXmlAttribute {
  name: string = '';
  value: string = '';
}

// 使用鸿蒙官方 XmlPullParser 解析 XML 并提取 RSS/Atom 数据
function parseFeedByXmlParser(url: string, xml: string): FeedLoadResult {
  const documentNode: XmlNode = parseXmlDocument(xml);
  const feedRoot: XmlNode | null = findFeedRoot(documentNode);
  if (!feedRoot) {
    throw new Error('未识别到 RSS 或 Atom 根节点');
  }

  if (isXmlNodeNamed(feedRoot, 'feed')) {
    return parseAtomFeedNode(url, feedRoot);
  }

  const channelNode: XmlNode | null = isXmlNodeNamed(feedRoot, 'channel') ? feedRoot : findFirstChild(feedRoot, ['channel']);
  if (!channelNode) {
    throw new Error('未识别到 RSS channel 节点');
  }

  return parseRssChannelNode(url, channelNode);
}

function parseRssChannelNode(url: string, channelNode: XmlNode): FeedLoadResult {
  const sourceTitle: string = decodeXml(getChildText(channelNode, ['title'])) || getHostName(url);
  const sourceId: string = makeId(url);
  const result: FeedLoadResult = new FeedLoadResult();
  const source: RssSource = new RssSource();

  source.id = sourceId;
  source.url = url;
  source.title = sourceTitle;
  source.description = stripTags(decodeXml(getChildText(channelNode, ['description'])));
  source.lastFetchedAt = Date.now();

  const items: XmlNode[] = findChildren(channelNode, ['item']);
  for (let index = 0; index < items.length; index += 1) {
    const item: XmlNode = items[index];
    const title: string = decodeXml(getChildText(item, ['title'])) || `未命名文章 ${index + 1}`;
    const link: string = decodeXml(getChildText(item, ['link']));
    if (!link.length) {
      continue;
    }

    const summaryHtml: string = getChildText(item, ['encoded', 'description']);
    const article: ArticleItem = new ArticleItem();
    article.id = makeId(`${sourceId}-${link}-${index}`);
    article.sourceId = sourceId;
    article.sourceTitle = sourceTitle;
    article.title = title;
    article.link = link;
    article.summary = stripTags(decodeXml(summaryHtml));
    article.publishedAt = decodeXml(getChildText(item, ['pubDate', 'date']));
    article.publishedAtMs = parseDate(article.publishedAt);
    article.imageUrl = extractImageUrlFromXmlNode(item, summaryHtml, link);
    result.articles.push(article);
  }

  source.articleCount = result.articles.length;
  result.source = source;
  return result;
}

function parseAtomFeedNode(url: string, feedNode: XmlNode): FeedLoadResult {
  const sourceTitle: string = decodeXml(getChildText(feedNode, ['title'])) || getHostName(url);
  const sourceId: string = makeId(url);
  const result: FeedLoadResult = new FeedLoadResult();
  const source: RssSource = new RssSource();

  source.id = sourceId;
  source.url = url;
  source.title = sourceTitle;
  source.description = stripTags(decodeXml(getChildText(feedNode, ['subtitle'])));
  source.lastFetchedAt = Date.now();

  const entries: XmlNode[] = findChildren(feedNode, ['entry']);
  for (let index = 0; index < entries.length; index += 1) {
    const entry: XmlNode = entries[index];
    const title: string = decodeXml(getChildText(entry, ['title'])) || `未命名文章 ${index + 1}`;
    const link: string = extractAtomLinkFromXmlNode(entry);
    if (!link.length) {
      continue;
    }

    const summaryHtml: string = getChildText(entry, ['content', 'summary']);
    const article: ArticleItem = new ArticleItem();
    article.id = makeId(`${sourceId}-${link}-${index}`);
    article.sourceId = sourceId;
    article.sourceTitle = sourceTitle;
    article.title = title;
    article.link = link;
    article.summary = stripTags(decodeXml(summaryHtml));
    article.publishedAt = decodeXml(getChildText(entry, ['updated', 'published']));
    article.publishedAtMs = parseDate(article.publishedAt);
    article.imageUrl = extractImageUrlFromXmlNode(entry, summaryHtml, link);
    result.articles.push(article);
  }

  source.articleCount = result.articles.length;
  result.source = source;
  return result;
}

// 使用 XmlPullParser 将 XML 字符串构建为 XmlNode 树
function parseXmlDocument(xmlText: string): XmlNode {
  const root: XmlNode = new XmlNode();
  root.name = '#document';
  root.localName = '#document';
  const stack: XmlNode[] = [root];

  const textEncoder: util.TextEncoder = new util.TextEncoder();
  const xmlBuffer: Uint8Array = textEncoder.encodeInto(xmlText);
  const parser: xml.XmlPullParser = new xml.XmlPullParser(xmlBuffer.buffer as object as ArrayBuffer, 'UTF-8');
  let pendingNode: XmlNode | null = null;
  let pendingAttributes: PendingXmlAttribute[] = [];

  const tagFunc = (name: string, value: string): boolean => {
    if (name.length > 0) {
      if (pendingNode) {
        pushPendingXmlNode(stack, pendingNode, pendingAttributes);
        pendingAttributes = [];
      }
      const node: XmlNode = new XmlNode();
      node.name = name;
      node.localName = getXmlLocalName(name);
      node.text = value || '';
      pendingNode = node;
    } else if (value.length > 0) {
      appendTextToCurrentNode(stack, value);
    }
    return true;
  };

  const attFunc = (name: string, value: string): boolean => {
    const attribute: PendingXmlAttribute = new PendingXmlAttribute();
    attribute.name = name;
    attribute.value = value;
    pendingAttributes.push(attribute);
    return true;
  };

  const tokenFunc = (_name: xml.EventType, value: xml.ParseInfo): boolean => {
    const depth: number = value.getDepth();
    if (pendingNode) {
      pushPendingXmlNode(stack, pendingNode, pendingAttributes);
      pendingNode = null;
      pendingAttributes = [];
      return true;
    }
    while (stack.length > 1 && stack.length - 1 >= depth) {
      stack.pop();
    }
    return true;
  };

  const options: xml.ParseOptions = {
    supportDoctype: true,
    ignoreNameSpace: false,
    tagValueCallbackFunction: tagFunc,
    attributeValueCallbackFunction: attFunc,
    tokenValueCallbackFunction: tokenFunc
  };
  parser.parseXml(options);

  if (pendingNode) {
    pushPendingXmlNode(stack, pendingNode, pendingAttributes);
  }

  return root;
}

// 在 document 的直接子节点中定位 RSS/Atom 根节点
function findFeedRoot(documentNode: XmlNode): XmlNode | null {
  for (let index = 0; index < documentNode.children.length; index += 1) {
    const child: XmlNode = documentNode.children[index];
    if (isXmlNodeNamed(child, 'rss') || isXmlNodeNamed(child, 'feed') || isXmlNodeNamed(child, 'channel')) {
      return child;
    }
  }
  return null;
}

// 在 node 的直接子节点中查找第一个匹配 localName 的节点
function findFirstChild(node: XmlNode, localNames: string[]): XmlNode | null {
  for (let index = 0; index < node.children.length; index += 1) {
    const child: XmlNode = node.children[index];
    if (matchesXmlLocalName(child.localName, localNames)) {
      return child;
    }
  }
  return null;
}

// 查找所有直接子节点中匹配 localName 的节点
function findChildren(node: XmlNode, localNames: string[]): XmlNode[] {
  const children: XmlNode[] = [];
  for (let index = 0; index < node.children.length; index += 1) {
    const child: XmlNode = node.children[index];
    if (matchesXmlLocalName(child.localName, localNames)) {
      children.push(child);
    }
  }
  return children;
}

// 递归查找所有后代节点中匹配 localName 的节点（用于 media:thumbnail 等深层标签）
function findDescendants(node: XmlNode, localNames: string[]): XmlNode[] {
  const matches: XmlNode[] = [];
  for (let index = 0; index < node.children.length; index += 1) {
    const child: XmlNode = node.children[index];
    if (matchesXmlLocalName(child.localName, localNames)) {
      matches.push(child);
    }
    const nestedMatches: XmlNode[] = findDescendants(child, localNames);
    for (let nestedIndex = 0; nestedIndex < nestedMatches.length; nestedIndex += 1) {
      matches.push(nestedMatches[nestedIndex]);
    }
  }
  return matches;
}

// 获取第一个匹配子节点的完整文本内容
function getChildText(node: XmlNode, localNames: string[]): string {
  const child: XmlNode | null = findFirstChild(node, localNames);
  if (!child) {
    return '';
  }
  return getXmlNodeText(child).trim();
}

// 递归获取节点及其所有后代的文本内容
function getXmlNodeText(node: XmlNode): string {
  let text: string = node.text;
  for (let index = 0; index < node.children.length; index += 1) {
    text += getXmlNodeText(node.children[index]);
  }
  return unwrapCdata(text).trim();
}

// Atom 链接提取：优先 rel=alternate 的 href，否则取第一个 link 的 href，兜底用 id
function extractAtomLinkFromXmlNode(entry: XmlNode): string {
  const links: XmlNode[] = findChildren(entry, ['link']);
  for (let index = 0; index < links.length; index += 1) {
    const rel: string = getXmlAttribute(links[index], 'rel');
    const href: string = getXmlAttribute(links[index], 'href');
    if (href.length > 0 && (!rel.length || rel === 'alternate')) {
      return decodeXml(href);
    }
  }
  return decodeXml(getChildText(entry, ['id']));
}

// 三层图片提取：media:thumbnail/content → enclosure → summary 中的 img 标签
function extractImageUrlFromXmlNode(itemNode: XmlNode, summaryHtml: string, articleLink: string): string {
  const mediaNodes: XmlNode[] = findDescendants(itemNode, ['thumbnail', 'content']);
  for (let index = 0; index < mediaNodes.length; index += 1) {
    const node: XmlNode = mediaNodes[index];
    const url: string = getXmlAttribute(node, 'url');
    if (url.length > 0 && (node.name.toLowerCase().startsWith('media:') || isImageMimeType(getXmlAttribute(node, 'type')))) {
      return normalizeAssetUrl(url, articleLink);
    }
  }

  const enclosureNode: XmlNode | null = findFirstChild(itemNode, ['enclosure']);
  if (enclosureNode) {
    const type: string = getXmlAttribute(enclosureNode, 'type');
    const url: string = getXmlAttribute(enclosureNode, 'url');
    if (url.length > 0 && isImageMimeType(type)) {
      return normalizeAssetUrl(url, articleLink);
    }
  }

  return extractImageUrlFromSummaryHtml(summaryHtml, articleLink);
}

function extractImageUrlFromSummaryHtml(summaryHtml: string, articleLink: string): string {
  const decodedHtml: string = decodeXml(summaryHtml);
  const imageMatch: RegExpMatchArray | null = decodedHtml.match(/<img\b[^>]*src=["']([^"']+)["']/i);
  if (imageMatch && imageMatch[1]) {
    return normalizeAssetUrl(decodeXml(imageMatch[1]), articleLink);
  }
  return '';
}

// 从节点属性列表中按 localName 或 name 获取属性值
function getXmlAttribute(node: XmlNode, localName: string): string {
  for (let index = 0; index < node.attributes.length; index += 1) {
    const attribute: XmlAttribute = node.attributes[index];
    if (attribute.localName === localName || attribute.name === localName) {
      return attribute.value;
    }
  }
  return '';
}

function isXmlNodeNamed(node: XmlNode, localName: string): boolean {
  return node.localName === localName || node.name === localName;
}

function matchesXmlLocalName(localName: string, localNames: string[]): boolean {
  for (let index = 0; index < localNames.length; index += 1) {
    if (localName === localNames[index]) {
      return true;
    }
  }
  return false;
}

// 剥离命名空间前缀，如 content:encoded → encoded
function getXmlLocalName(name: string): string {
  const colonIndex: number = name.indexOf(':');
  if (colonIndex >= 0 && colonIndex < name.length - 1) {
    return name.slice(colonIndex + 1);
  }
  return name;
}

// 将 XmlPullParser 回调中累积的节点正式加入 DOM 树并压栈
function pushPendingXmlNode(stack: XmlNode[], node: XmlNode, pendingAttributes: PendingXmlAttribute[]): void {
  for (let index = 0; index < pendingAttributes.length; index += 1) {
    const pendingAttribute: PendingXmlAttribute = pendingAttributes[index];
    const attribute: XmlAttribute = new XmlAttribute();
    attribute.name = pendingAttribute.name;
    attribute.localName = getXmlLocalName(pendingAttribute.name);
    attribute.value = decodeXml(pendingAttribute.value);
    node.attributes.push(attribute);
  }

  stack[stack.length - 1].children.push(node);
  stack.push(node);
}

function appendTextToCurrentNode(stack: XmlNode[], text: string): void {
  if (!text.length || stack.length === 0) {
    return;
  }
  stack[stack.length - 1].text += text;
}

// 判断 MIME 类型是否为图片
function isImageMimeType(value: string): boolean {
  return value.toLowerCase().startsWith('image/');
}

// 正则方式解析 RSS 2.0 的 item 条目
function parseRssItems(xml: string, sourceId: string, sourceTitle: string): ArticleItem[] {
  const items: string[] = xml.match(/<item\b[\s\S]*?<\/item>/g) || [];
  const articles: ArticleItem[] = [];

  for (let index = 0; index < items.length; index += 1) {
    const item: string = items[index];
    const title: string = decodeXml(extractTagValue(item, ['title'])) || `未命名文章 ${index + 1}`;
    const link: string = decodeXml(extractTagValue(item, ['link']));
    if (!link.length) {
      continue;
    }

    const summaryHtml: string = extractTagValue(item, ['content:encoded', 'description']);
    const article: ArticleItem = new ArticleItem();
    article.id = makeId(`${sourceId}-${link}-${index}`);
    article.sourceId = sourceId;
    article.sourceTitle = sourceTitle;
    article.title = title;
    article.link = link;
    article.summary = stripTags(decodeXml(summaryHtml));
    article.publishedAt = decodeXml(extractTagValue(item, ['pubDate', 'dc:date']));
    article.publishedAtMs = parseDate(article.publishedAt);
    article.imageUrl = extractImageUrl(item, summaryHtml, link);
    articles.push(article);
  }

  return articles;
}

function parseAtomEntries(xml: string, sourceId: string, sourceTitle: string): ArticleItem[] {
  const entries: string[] = xml.match(/<entry\b[\s\S]*?<\/entry>/g) || [];
  const articles: ArticleItem[] = [];

  for (let index = 0; index < entries.length; index += 1) {
    const entry: string = entries[index];
    const title: string = decodeXml(extractTagValue(entry, ['title'])) || `未命名文章 ${index + 1}`;
    const link: string = extractAtomLink(entry);
    if (!link.length) {
      continue;
    }

    const summaryHtml: string = extractTagValue(entry, ['content', 'summary']);
    const article: ArticleItem = new ArticleItem();
    article.id = makeId(`${sourceId}-${link}-${index}`);
    article.sourceId = sourceId;
    article.sourceTitle = sourceTitle;
    article.title = title;
    article.link = link;
    article.summary = stripTags(decodeXml(summaryHtml));
    article.publishedAt = decodeXml(extractTagValue(entry, ['updated', 'published']));
    article.publishedAtMs = parseDate(article.publishedAt);
    article.imageUrl = extractImageUrl(entry, summaryHtml, link);
    articles.push(article);
  }

  return articles;
}

function extractFeedTitle(payload: string, isAtom: boolean): string {
  if (isAtom) {
    return decodeXml(extractTagValue(payload, ['title']));
  }

  const channelMatch: RegExpMatchArray | null = payload.match(/<channel\b[\s\S]*?<\/channel>/i);
  if (!channelMatch || !channelMatch[0]) {
    return decodeXml(extractTagValue(payload, ['title']));
  }

  return decodeXml(extractTagValue(channelMatch[0], ['title']));
}

function extractTagValue(content: string, tagNames: string[]): string {
  for (let index = 0; index < tagNames.length; index += 1) {
    const tag: string = tagNames[index];
    const regex: RegExp = new RegExp(`<${tag}(?:\\s[^>]*)?>([\\s\\S]*?)<\\/${tag}>`, 'i');
    const match: RegExpMatchArray | null = content.match(regex);
    if (match && match[1]) {
      return unwrapCdata(match[1]).trim();
    }
  }
  return '';
}

function extractAtomLink(entry: string): string {
  const alternate: RegExpMatchArray | null = entry.match(/<link\b[^>]*href=["']([^"']+)["'][^>]*rel=["']alternate["'][^>]*\/?>/i);
  if (alternate && alternate[1]) {
    return decodeXml(alternate[1]);
  }

  const fallback: RegExpMatchArray | null = entry.match(/<link\b[^>]*href=["']([^"']+)["'][^>]*\/?>/i);
  if (fallback && fallback[1]) {
    return decodeXml(fallback[1]);
  }

  return decodeXml(extractTagValue(entry, ['id']));
}

function extractImageUrl(itemBlock: string, summaryHtml: string, articleLink: string): string {
  const mediaMatch: RegExpMatchArray | null = itemBlock.match(/<(?:media:thumbnail|media:content)\b[^>]*url=["']([^"']+)["']/i);
  if (mediaMatch && mediaMatch[1]) {
    return normalizeAssetUrl(decodeXml(mediaMatch[1]), articleLink);
  }

  const enclosureMatch: RegExpMatchArray | null = itemBlock.match(/<enclosure\b[^>]*url=["']([^"']+)["'][^>]*type=["']image\/[^"']+["']/i);
  if (enclosureMatch && enclosureMatch[1]) {
    return normalizeAssetUrl(decodeXml(enclosureMatch[1]), articleLink);
  }

  const decodedHtml: string = decodeXml(summaryHtml);
  const imageMatch: RegExpMatchArray | null = decodedHtml.match(/<img\b[^>]*src=["']([^"']+)["']/i);
  if (imageMatch && imageMatch[1]) {
    return normalizeAssetUrl(decodeXml(imageMatch[1]), articleLink);
  }

  return '';
}

function unwrapCdata(value: string): string {
  return value.replace(/<!\[CDATA\[/g, '').replace(/]]>/g, '').trim();
}

function stripTags(value: string): string {
  const stripped: string = value
    .replace(/<br\s*\/?>/gi, ' ')
    .replace(/<\/p>/gi, ' ')
    .replace(/<[^>]+>/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

  if (stripped.length > 140) {
    return `${stripped.slice(0, 140)}...`;
  }
  return stripped;
}

function decodeXml(value: string): string {
  return value
    .replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, '\'')
    .replace(/&#x27;/g, '\'')
    .replace(/&nbsp;/g, ' ');
}

function normalizeUrl(url: string): string {
  const trimmed: string = url.trim();
  if (!trimmed) {
    throw new Error('请输入 RSS 源地址');
  }
  if (!/^https?:\/\//i.test(trimmed)) {
    throw new Error('RSS 源地址必须以 http:// 或 https:// 开头');
  }
  return trimmed;
}

function parseDate(value: string): number {
  if (!value) {
    return 0;
  }

  const timestamp: number = Date.parse(value);
  if (Number.isNaN(timestamp)) {
    return 0;
  }
  return timestamp;
}

function getHostName(url: string): string {
  const match: RegExpMatchArray | null = url.match(/^https?:\/\/([^/]+)/i);
  if (match && match[1]) {
    return match[1];
  }
  return '未命名源';
}

function normalizeAssetUrl(url: string, articleLink: string): string {
  if (!url.length) {
    return '';
  }

  if (/^https?:\/\//i.test(url)) {
    return url;
  }

  if (url.startsWith('//')) {
    const match: RegExpMatchArray | null = articleLink.match(/^(https?):\/\//i);
    if (match && match[1]) {
      return `${match[1]}:${url}`;
    }
    return `https:${url}`;
  }

  if (url.startsWith('/')) {
    const originMatch: RegExpMatchArray | null = articleLink.match(/^(https?:\/\/[^/]+)/i);
    if (originMatch && originMatch[1]) {
      return `${originMatch[1]}${url}`;
    }
  }

  const baseMatch: RegExpMatchArray | null = articleLink.match(/^(https?:\/\/.*\/)/i);
  if (baseMatch && baseMatch[1]) {
    return `${baseMatch[1]}${url}`;
  }

  return url;
}

function makeId(seed: string): string {
  let hash: number = 0;
  for (let index = 0; index < seed.length; index += 1) {
    hash = ((hash << 5) - hash) + seed.charCodeAt(index);
    hash |= 0;
  }
  return `rss_${Math.abs(hash)}`;
}
