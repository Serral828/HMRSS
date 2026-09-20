import { ArticleItem } from './RssService';

export const FAVORITE_TAG_DEFAULT_ID: string = 'tag_default';
export const FAVORITE_TAG_DEFAULT_NAME: string = '未分类';

export class FavoriteTag {
  id: string = '';
  name: string = '';
}

export class FavoriteArticleRecord {
  article: ArticleItem = new ArticleItem();
  tagId: string = FAVORITE_TAG_DEFAULT_ID;
}
