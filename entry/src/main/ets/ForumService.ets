import { http } from '@kit.NetworkKit';
import { parseJsonObject } from './JsonUtils';

const FORUM_API_BASE_URL: string = 'http://149.104.21.123:3000';

export class ForumUser {
  id: number = 0;
  email: string = '';
  username: string = '';
  avatar: string = '';
}

export class ForumAuthResult {
  token: string = '';
  user: ForumUser = new ForumUser();
}

export class ForumPost {
  id: number = 0;
  title: string = '';
  content: string = '';
  createdAt: string = '';
  likes: number = 0;
  dislikes: number = 0;
  commentCount: number = 0;
  myVote: number = 0;
  author: ForumUser = new ForumUser();
}

export class ForumComment {
  id: number = 0;
  postId: number = 0;
  content: string = '';
  createdAt: string = '';
  author: ForumUser = new ForumUser();
}

export class ForumMessage {
  id: number = 0;
  postId: number = 0;
  postTitle: string = '';
  content: string = '';
  createdAt: string = '';
  commenter: ForumUser = new ForumUser();
}

class ForumAuthResponse {
  token: string = '';
  user?: ForumUser;
}

class ForumUserResponse extends ForumUser {
  user?: ForumUser;
}

class ForumPostsResponse {
  posts: ForumPost[] = [];
}

class ForumCommentsResponse {
  comments: ForumComment[] = [];
}

class ForumMessagesResponse {
  messages: ForumMessage[] = [];
}

class ForumErrorResponse {
  error: string = '';
}

class ForumRequestHeader {
  'Content-Type': string = 'application/json';
  Authorization?: string;
}

class ForumGetRequestOptions {
  method: http.RequestMethod = http.RequestMethod.GET;
  expectDataType: http.HttpDataType = http.HttpDataType.STRING;
  connectTimeout: number = 12000;
  readTimeout: number = 30000;
  header: ForumRequestHeader = new ForumRequestHeader();
}

class ForumPostRequestOptions {
  method: http.RequestMethod = http.RequestMethod.POST;
  expectDataType: http.HttpDataType = http.HttpDataType.STRING;
  connectTimeout: number = 12000;
  readTimeout: number = 30000;
  header: ForumRequestHeader = new ForumRequestHeader();
  extraData: string = '';
}

export async function registerForumAccount(email: string, password: string): Promise<ForumAuthResult> {
  return parseAuthResult(await requestForumApi('/api/auth/register', 'POST', '', buildAuthBody(email, password)));
}

export async function loginForumAccount(email: string, password: string): Promise<ForumAuthResult> {
  return parseAuthResult(await requestForumApi('/api/auth/login', 'POST', '', buildAuthBody(email, password)));
}

export async function loadForumProfile(token: string): Promise<ForumUser> {
  const data: ForumUserResponse = parseJsonObject<ForumUserResponse>(
    await requestForumApi('/api/forum/profile', 'GET', token, ''),
    new ForumUserResponse()
  );
  return parseForumUser(data.user ? data.user : data);
}

export async function saveForumProfile(token: string, username: string, avatar: string): Promise<ForumUser> {
  const data: ForumUserResponse = parseJsonObject<ForumUserResponse>(
    await requestForumApi('/api/forum/profile', 'POST', token, buildProfileBody(username, avatar)),
    new ForumUserResponse()
  );
  return parseForumUser(data.user ? data.user : data);
}

export async function loadForumPosts(token: string): Promise<ForumPost[]> {
  const data: ForumPostsResponse = parseJsonObject<ForumPostsResponse>(
    await requestForumApi('/api/forum/posts', 'GET', token, ''),
    new ForumPostsResponse()
  );
  return parseForumPosts(data.posts);
}

export async function createForumPost(token: string, title: string, content: string): Promise<void> {
  await requestForumApi('/api/forum/posts', 'POST', token, buildPostBody(title, content));
}

export async function loadForumComments(token: string, postId: number): Promise<ForumComment[]> {
  const data: ForumCommentsResponse = parseJsonObject<ForumCommentsResponse>(
    await requestForumApi(`/api/forum/posts/${postId}/comments`, 'GET', token, ''),
    new ForumCommentsResponse()
  );
  return parseForumComments(data.comments);
}

export async function createForumComment(token: string, postId: number, content: string): Promise<void> {
  await requestForumApi(`/api/forum/posts/${postId}/comments`, 'POST', token, buildCommentBody(content));
}

export async function voteForumPost(token: string, postId: number, value: number): Promise<void> {
  await requestForumApi(`/api/forum/posts/${postId}/vote`, 'POST', token, `{"value":${value}}`);
}

export async function loadForumMessages(token: string): Promise<ForumMessage[]> {
  const data: ForumMessagesResponse = parseJsonObject<ForumMessagesResponse>(
    await requestForumApi('/api/forum/messages', 'GET', token, ''),
    new ForumMessagesResponse()
  );
  return parseForumMessages(data.messages);
}

function buildAuthBody(email: string, password: string): string {
  return '{' +
    '"email":"' + escapeJson(email.trim()) + '",' +
    '"password":"' + escapeJson(password) + '"' +
    '}';
}

function buildProfileBody(username: string, avatar: string): string {
  return '{' +
    '"username":"' + escapeJson(username.trim()) + '",' +
    '"avatar":"' + escapeJson(avatar.trim()) + '"' +
    '}';
}

function buildPostBody(title: string, content: string): string {
  return '{' +
    '"title":"' + escapeJson(title.trim()) + '",' +
    '"content":"' + escapeJson(content.trim()) + '"' +
    '}';
}

function buildCommentBody(content: string): string {
  return '{"content":"' + escapeJson(content.trim()) + '"}';
}

function requestForumApi(path: string, method: string, token: string, body: string): Promise<string> {
  const client = http.createHttp();
  const normalizedToken: string = token.trim();
  const header: ForumRequestHeader = new ForumRequestHeader();
  if (normalizedToken.length > 0) {
    header.Authorization = `Bearer ${normalizedToken}`;
  }

  if (method === 'GET') {
    const options: ForumGetRequestOptions = new ForumGetRequestOptions();
    options.header = header;
    return client.request(`${FORUM_API_BASE_URL}${path}`, options).then((response: http.HttpResponse) => {
      try {
        return parseForumApiResponse(response);
      } finally {
        client.destroy();
      }
    }).catch((error: Error) => {
      client.destroy();
      throw error;
    });
  }

  const options: ForumPostRequestOptions = new ForumPostRequestOptions();
  options.header = header;
  options.extraData = body.length > 0 ? body : '{}';
  return client.request(`${FORUM_API_BASE_URL}${path}`, options).then((response: http.HttpResponse) => {
    try {
      return parseForumApiResponse(response);
    } finally {
      client.destroy();
    }
  }).catch((error: Error) => {
    client.destroy();
    throw error;
  });
}

function parseForumApiResponse(response: http.HttpResponse): string {
  const rawText: string = String(response.result ?? '');
  if (response.responseCode < 200 || response.responseCode >= 300) {
    const detail: string = parseJsonObject<ForumErrorResponse>(rawText, new ForumErrorResponse()).error;
    throw new Error(detail.length > 0 ? detail : `服务器请求失败（${response.responseCode}）`);
  }
  return rawText;
}

function parseAuthResult(rawText: string): ForumAuthResult {
  const data: ForumAuthResponse = parseJsonObject<ForumAuthResponse>(rawText, new ForumAuthResponse());
  const result: ForumAuthResult = new ForumAuthResult();
  result.token = data.token;
  result.user = parseForumUser(data.user ? data.user : new ForumUser());
  if (!result.token.length) {
    throw new Error('登录结果缺少 token');
  }
  return result;
}

function parseForumPosts(items: ForumPost[]): ForumPost[] {
  const posts: ForumPost[] = [];
  for (let index = 0; index < items.length; index += 1) {
    posts.push(parseForumPost(items[index]));
  }
  return posts;
}

function parseForumPost(data: ForumPost): ForumPost {
  const post: ForumPost = new ForumPost();
  post.id = data.id || 0;
  post.title = data.title || '';
  post.content = data.content || '';
  post.createdAt = data.createdAt || '';
  post.likes = data.likes || 0;
  post.dislikes = data.dislikes || 0;
  post.commentCount = data.commentCount || 0;
  post.myVote = data.myVote || 0;
  post.author = parseForumUser(data.author ? data.author : new ForumUser());
  return post;
}

function parseForumComments(items: ForumComment[]): ForumComment[] {
  const comments: ForumComment[] = [];
  for (let index = 0; index < items.length; index += 1) {
    comments.push(parseForumComment(items[index]));
  }
  return comments;
}

function parseForumComment(data: ForumComment): ForumComment {
  const comment: ForumComment = new ForumComment();
  comment.id = data.id || 0;
  comment.postId = data.postId || 0;
  comment.content = data.content || '';
  comment.createdAt = data.createdAt || '';
  comment.author = parseForumUser(data.author ? data.author : new ForumUser());
  return comment;
}

function parseForumMessages(items: ForumMessage[]): ForumMessage[] {
  const messages: ForumMessage[] = [];
  for (let index = 0; index < items.length; index += 1) {
    messages.push(parseForumMessage(items[index]));
  }
  return messages;
}

function parseForumMessage(data: ForumMessage): ForumMessage {
  const message: ForumMessage = new ForumMessage();
  message.id = data.id || 0;
  message.postId = data.postId || 0;
  message.postTitle = data.postTitle || '';
  message.content = data.content || '';
  message.createdAt = data.createdAt || '';
  message.commenter = parseForumUser(data.commenter ? data.commenter : new ForumUser());
  return message;
}

function parseForumUser(data: ForumUser): ForumUser {
  const user: ForumUser = new ForumUser();
  user.id = data.id || 0;
  user.email = data.email || '';
  user.username = data.username || '';
  user.avatar = data.avatar || '';
  return user;
}

function escapeJson(value: string): string {
  return value
    .replace(/\\/g, '\\\\')
    .replace(/"/g, '\\"')
    .replace(/\n/g, '\\n')
    .replace(/\r/g, '\\r')
    .replace(/\t/g, '\\t');
}
