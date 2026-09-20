import { router } from '@kit.ArkUI';
import { FAVORITE_TAG_DEFAULT_ID, FavoriteArticleRecord, FavoriteTag } from '../FavoriteData';
import { createFavoriteTag, deleteFavoriteTag, getFavoriteArticleRecords, getFavoriteTags, removeFavoriteArticle, setCurrentArticle } from '../RssStore';
import { ThemePalette, applyThemeMode, getThemePalette, THEME_MODE_DARK, THEME_MODE_LIGHT } from '../Theme';
import { loadStoredThemeMode } from '../RssPersistence';

@Entry
@Component
struct Favorites {
  @State private favoriteRecords: FavoriteArticleRecord[] = [];
  @State private visibleFavoriteRecords: FavoriteArticleRecord[] = [];
  @State private favoriteTags: FavoriteTag[] = [];
  @State private selectedTagId: string = '';
  @State private resolvedThemeMode: string = THEME_MODE_LIGHT;
  @State private statusText: string = '收藏的文章与标签会保存在本地。';
  @State private pressedArticleId: string = '';
  @State private pressedTagId: string = '';
  @State private newTagName: string = '';
  @State private createTagPressed: boolean = false;
  @State private tagEditMode: boolean = false;
  @State private editTagPressed: boolean = false;

  aboutToAppear(): void {
    this.syncTheme();
    this.reloadData();
  }

  onPageShow(): void {
    this.syncTheme();
    this.reloadData();
  }

  private syncTheme(): void {
    this.resolvedThemeMode = applyThemeMode(loadStoredThemeMode());
  }

  private theme(): ThemePalette {
    return getThemePalette(this.resolvedThemeMode);
  }

  private reloadData(): void {
    this.favoriteTags = getFavoriteTags();
    this.favoriteRecords = getFavoriteArticleRecords();
    this.syncSelectedTag();
    this.applyFilters();
  }

  private syncSelectedTag(): void {
    if (!this.selectedTagId.length) {
      return;
    }

    for (let index = 0; index < this.favoriteTags.length; index += 1) {
      if (this.favoriteTags[index].id === this.selectedTagId) {
        return;
      }
    }
    this.selectedTagId = '';
  }

  private applyFilters(): void {
    const nextVisible: FavoriteArticleRecord[] = [];
    for (let index = 0; index < this.favoriteRecords.length; index += 1) {
      const record: FavoriteArticleRecord = this.favoriteRecords[index];
      if (this.selectedTagId.length > 0 && record.tagId !== this.selectedTagId) {
        continue;
      }
      nextVisible.push(record);
    }
    this.visibleFavoriteRecords = nextVisible;

    if (this.selectedTagId.length > 0) {
      this.statusText = `${this.favoriteTagName(this.selectedTagId)} · ${this.visibleFavoriteRecords.length} 篇文章`;
    } else {
      this.statusText = `共 ${this.favoriteRecords.length} 篇收藏文章`;
    }
  }

  private favoriteTagName(tagId: string): string {
    for (let index = 0; index < this.favoriteTags.length; index += 1) {
      if (this.favoriteTags[index].id === tagId) {
        return this.favoriteTags[index].name;
      }
    }
    return '未分类';
  }

  private navigateBack(): void {
    try {
      router.back();
    } catch (error) {
      this.statusText = (error as Error).message || '返回失败';
    }
  }

  private navigateTo(url: string): void {
    try {
      router.pushUrl({ url });
    } catch (error) {
      this.statusText = (error as Error).message || '页面跳转失败';
    }
  }

  private openArticle(record: FavoriteArticleRecord): void {
    setCurrentArticle(record.article);
    this.navigateTo('pages/ArticleDetail');
  }

  private removeFavorite(articleId: string): void {
    removeFavoriteArticle(articleId);
    this.reloadData();
    this.statusText = '已从收藏夹移除。';
  }

  private createTag(): void {
    const normalizedName: string = this.newTagName.trim();
    if (!normalizedName.length) {
      this.statusText = '请输入标签名称';
      this.createTagPressed = false;
      return;
    }

    const tag: FavoriteTag = createFavoriteTag(normalizedName);
    this.selectedTagId = tag.id;
    this.newTagName = '';
    this.reloadData();
    this.statusText = `已新建标签：${tag.name}`;
    this.createTagPressed = false;
  }

  private toggleTagEditMode(): void {
    this.tagEditMode = !this.tagEditMode;
    this.editTagPressed = false;
    if (!this.tagEditMode) {
      this.newTagName = '';
    }
  }

  private favoriteArticleCount(tagId: string): number {
    let count: number = 0;
    for (let index = 0; index < this.favoriteRecords.length; index += 1) {
      if (this.favoriteRecords[index].tagId === tagId) {
        count += 1;
      }
    }
    return count;
  }

  private deleteTag(tag: FavoriteTag): void {
    if (tag.id === FAVORITE_TAG_DEFAULT_ID) {
      this.statusText = '“未分类”标签不可删除';
      return;
    }

    const articleCount: number = this.favoriteArticleCount(tag.id);
    deleteFavoriteTag(tag.id);
    if (this.selectedTagId === tag.id) {
      this.selectedTagId = '';
    }
    this.reloadData();
    if (articleCount > 0) {
      this.statusText = `已删除标签：${tag.name}，${articleCount} 篇文章已移至未分类。`;
    } else {
      this.statusText = `已删除标签：${tag.name}`;
    }
  }

  private selectTag(tagId: string): void {
    this.selectedTagId = tagId;
    this.applyFilters();
  }

  private isTagSelected(tagId: string): boolean {
    return this.selectedTagId === tagId;
  }

  private handleArticleTouch(id: string, type: TouchType): void {
    if (type === TouchType.Down) {
      this.pressedArticleId = id;
      return;
    }
    if (this.pressedArticleId === id) {
      this.pressedArticleId = '';
    }
  }

  @Builder
  private FilterChip(tagId: string, label: string) {
    Text(label)
      .fontSize(13)
      .fontColor(this.isTagSelected(tagId) ? Color.White : this.theme().textPrimary)
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .backgroundColor(this.isTagSelected(tagId) ? this.theme().accent : this.theme().cardBackground)
      .borderRadius(14)
      .border({ width: 1, color: this.isTagSelected(tagId) ? this.theme().accent : this.theme().borderColor })
      .scale({ x: this.pressedTagId === tagId ? 0.985 : 1, y: this.pressedTagId === tagId ? 0.985 : 1 })
      .animation({ duration: 120, curve: Curve.EaseOut })
      .onTouch((event: TouchEvent) => {
        this.pressedTagId = event.type === TouchType.Down ? tagId : '';
      })
      .onClick(() => {
        this.selectTag(tagId);
      })
  }

  @Builder
  private EditableTagChip(tag: FavoriteTag) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Text(tag.name)
        .fontSize(13)
        .fontColor(this.theme().textPrimary)
        .padding({ left: 14, right: tag.id === FAVORITE_TAG_DEFAULT_ID ? 14 : 24, top: 10, bottom: 10 })
        .backgroundColor(this.theme().cardBackground)
        .borderRadius(14)
        .border({ width: 1, color: this.theme().borderColor })

      if (tag.id !== FAVORITE_TAG_DEFAULT_ID) {
        Text('×')
          .fontSize(10)
          .fontColor(Color.White)
          .width(16)
          .height(16)
          .textAlign(TextAlign.Center)
          .backgroundColor('#D94C4C')
          .borderRadius(8)
      }
    }
    .scale({ x: this.pressedTagId === tag.id ? 0.985 : 1, y: this.pressedTagId === tag.id ? 0.985 : 1 })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .onTouch((event: TouchEvent) => {
      this.pressedTagId = event.type === TouchType.Down ? tag.id : '';
    })
    .onClick(() => {
      this.deleteTag(tag);
    })
  }

  @Builder
  private FavoriteCard(record: FavoriteArticleRecord) {
    Column({ space: 12 }) {
      Row({ space: 14 }) {
        if (record.article.imageUrl) {
          Image(record.article.imageUrl)
            .width(88)
            .height(88)
            .borderRadius(16)
            .objectFit(ImageFit.Cover)
            .backgroundColor(this.theme().softBackground)
        }

        Column({ space: 8 }) {
          Text(record.article.title)
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme().textPrimary)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(record.article.summary || '点击进入原文阅读')
            .fontSize(13)
            .fontColor(this.theme().textSecondary)
            .lineHeight(20)
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Row({ space: 8 }) {
            Text(this.favoriteTagName(record.tagId))
              .fontSize(11)
              .fontColor(this.theme().textPrimary)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .backgroundColor(this.theme().softBackground)
              .borderRadius(10)

            Blank()

            Text(record.article.publishedAt || '时间未知')
              .fontSize(11)
              .fontColor(this.theme().textSecondary)
          }
          .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      Row() {
        Blank()

        Text('取消收藏')
          .fontSize(13)
          .fontColor(this.theme().textPrimary)
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .backgroundColor(this.theme().softBackground)
          .borderRadius(14)
          .onClick(() => {
            this.removeFavorite(record.article.id);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(this.theme().cardBackground)
    .borderRadius(20)
    .scale({
      x: this.pressedArticleId === record.article.id ? 0.985 : 1,
      y: this.pressedArticleId === record.article.id ? 0.985 : 1
    })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .shadow({ radius: 14, color: '#10000000', offsetY: 8 })
    .onTouch((event: TouchEvent) => {
      this.handleArticleTouch(record.article.id, event.type);
    })
    .onClick(() => {
      this.openArticle(record);
    })
  }

  build() {
    Column() {
      Column({ space: 14 }) {
        Row() {
          Image(this.resolvedThemeMode === THEME_MODE_DARK ? $r('app.media.ic_public_back_light') : $r('app.media.ic_public_back_dark'))
            .width(40)
            .height(40)
            .padding(8)
            .objectFit(ImageFit.Contain)
            .onClick(() => {
              this.navigateBack();
            })

          Blank()
        }
        .width('100%')

        Text('收藏夹')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.theme().textPrimary)
          .width('100%')
          .textAlign(TextAlign.Start)

        Text(this.statusText)
          .fontSize(12)
          .fontColor(this.theme().textSecondary)
          .width('100%')
          .textAlign(TextAlign.Start)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: 12 })

      Column({ space: 12 }) {
        Row() {
          Text('标签')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme().textPrimary)

          Blank()

          Text(this.tagEditMode ? '完成' : '编辑')
            .fontSize(13)
            .fontColor(this.theme().textPrimary)
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .backgroundColor(this.theme().softBackground)
            .borderRadius(14)
            .scale({ x: this.editTagPressed ? 0.985 : 1, y: this.editTagPressed ? 0.985 : 1 })
            .animation({ duration: 120, curve: Curve.EaseOut })
            .onTouch((event: TouchEvent) => {
              this.editTagPressed = event.type === TouchType.Down;
            })
            .onClick(() => {
              this.toggleTagEditMode();
            })
        }
        .width('100%')

        Scroll() {
          Row({ space: 10 }) {
            if (!this.tagEditMode) {
              this.FilterChip('', '全部')
            }
            ForEach(this.favoriteTags, (tag: FavoriteTag) => {
              if (this.tagEditMode) {
                this.EditableTagChip(tag)
              } else {
                this.FilterChip(tag.id, tag.name)
              }
            }, (tag: FavoriteTag) => tag.id)
          }
          .padding({ right: 20 })
        }
        .width('100%')
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)

        if (this.tagEditMode) {
          Text('编辑状态下点击带红叉的标签即可删除，删除后文章会转入“未分类”。')
            .fontSize(12)
            .fontColor(this.theme().textSecondary)
            .width('100%')

          Row({ space: 10 }) {
            TextInput({ text: this.newTagName, placeholder: '新建收藏标签' })
              .height(48)
              .fontSize(14)
              .layoutWeight(1)
              .backgroundColor(this.theme().cardBackground)
              .borderRadius(16)
              .padding({ left: 14, right: 14 })
              .onChange((value: string) => {
                this.newTagName = value;
              })

            Text('新建')
              .fontSize(13)
              .fontColor(Color.White)
              .padding({ left: 16, right: 16, top: 12, bottom: 12 })
              .backgroundColor(this.theme().accent)
              .borderRadius(14)
              .scale({ x: this.createTagPressed ? 0.985 : 1, y: this.createTagPressed ? 0.985 : 1 })
              .animation({ duration: 120, curve: Curve.EaseOut })
              .onTouch((event: TouchEvent) => {
                this.createTagPressed = event.type === TouchType.Down;
              })
              .onClick(() => {
                this.createTag();
              })
          }
          .width('100%')
        }
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 0, bottom: 12 })

      Scroll() {
        Column({ space: 14 }) {
          if (this.favoriteRecords.length === 0) {
            Column({ space: 12 }) {
              Text('还没有收藏文章')
                .fontSize(20)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme().textPrimary)

              Text('在文章详情页点击右上角星标，可选择标签后加入收藏夹。')
                .fontSize(13)
                .fontColor(this.theme().textSecondary)
                .lineHeight(20)
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .padding(24)
            .backgroundColor(this.theme().cardBackground)
            .borderRadius(22)
          } else if (this.visibleFavoriteRecords.length === 0) {
            Column({ space: 12 }) {
              Text('当前标签下没有收藏文章')
                .fontSize(20)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme().textPrimary)

              Text('可以切换到其他标签，或在文章详情页收藏到当前标签。')
                .fontSize(13)
                .fontColor(this.theme().textSecondary)
                .lineHeight(20)
                .textAlign(TextAlign.Center)
            }
            .width('100%')
            .padding(24)
            .backgroundColor(this.theme().cardBackground)
            .borderRadius(22)
          } else {
            ForEach(this.visibleFavoriteRecords, (record: FavoriteArticleRecord) => {
              this.FavoriteCard(record)
            }, (record: FavoriteArticleRecord) => record.article.id)
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 0, bottom: 24 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Start)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.theme().pageBackground)
  }
}
