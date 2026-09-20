import { router } from '@kit.ArkUI';
import { ArticleItem, RssSource } from '../RssService';
import { RefreshAllResult, getArticles, getSources, refreshAllSources, setCurrentArticle } from '../RssStore';
import { ThemePalette, applyThemeMode, getThemePalette, THEME_MODE_DARK, THEME_MODE_LIGHT } from '../Theme';
import { loadStoredThemeMode } from '../RssPersistence';

@Entry
@Component
struct Index {
  private filterApplyTimer: number = -1;
  @State private articles: ArticleItem[] = [];
  @State private visibleArticles: ArticleItem[] = [];
  @State private sources: RssSource[] = [];
  @State private sourceCount: number = 0;
  @State private searchKeyword: string = '';
  @State private selectedSourceIds: string[] = [];
  @State private statusText: string = '导入 RSS 源后，可在这里统一搜索与阅读文章。';
  @State private refreshing: boolean = false;
  @State private pressedArticleId: string = '';
  @State private fabPressed: boolean = false;
  @State private resolvedThemeMode: string = THEME_MODE_LIGHT;

  aboutToAppear(): void {
    this.syncTheme();
    this.reloadData();
    this.tryRestoreArticles();
  }

  onPageShow(): void {
    this.syncTheme();
    this.reloadData();
    this.tryRestoreArticles();
  }

  aboutToDisappear(): void {
    this.cancelScheduledFilterApply();
  }

  private syncTheme(): void {
    this.resolvedThemeMode = applyThemeMode(loadStoredThemeMode());
  }

  private theme(): ThemePalette {
    return getThemePalette(this.resolvedThemeMode);
  }

  private reloadData(): void {
    this.articles = getArticles();
    this.sources = getSources();
    this.sourceCount = this.sources.length;
    this.syncSelectedSources();
    this.applyArticleFilters();
  }

  private tryRestoreArticles(): void {
    if (this.sourceCount > 0 && this.articles.length === 0 && !this.refreshing) {
      this.statusText = '正在恢复已保存的 RSS 内容...';
      this.refreshAll();
    }
  }

  private applyArticleFilters(): void {
    const keyword: string = this.searchKeyword.trim().toLowerCase();
    const nextVisible: ArticleItem[] = [];

    for (let index = 0; index < this.articles.length; index += 1) {
      const article: ArticleItem = this.articles[index];
      if (!this.matchesSourceFilter(article.sourceId)) {
        continue;
      }

      if (keyword.length > 0 &&
        !article.title.toLowerCase().includes(keyword) &&
        !article.sourceTitle.toLowerCase().includes(keyword) &&
        !article.summary.toLowerCase().includes(keyword)) {
        continue;
      }

      nextVisible.push(article);
    }

    this.visibleArticles = nextVisible;
  }

  private scheduleApplyArticleFilters(): void {
    this.cancelScheduledFilterApply();

    try {
      this.filterApplyTimer = setTimeout(() => {
        this.filterApplyTimer = -1;
        this.applyArticleFilters();
      }, 16) as number;
    } catch (error) {
      this.filterApplyTimer = -1;
      this.applyArticleFilters();
    }
  }

  private cancelScheduledFilterApply(): void {
    if (this.filterApplyTimer < 0) {
      return;
    }

    try {
      clearTimeout(this.filterApplyTimer);
    } catch (error) {
    }
    this.filterApplyTimer = -1;
  }

  private async refreshAll(): Promise<void> {
    if (this.refreshing || this.sourceCount === 0) {
      return;
    }

    try {
      this.refreshing = true;
      this.statusText = '正在快速刷新 RSS 源...';
      const refreshResult: RefreshAllResult = await refreshAllSources();
      this.reloadData();
      if (refreshResult.failedCount > 0) {
        this.statusText = `已快速刷新 ${refreshResult.successCount}/${refreshResult.totalCount} 个源，较慢源已跳过。`;
      } else {
        this.statusText = `刷新完成，共 ${this.articles.length} 篇文章。`;
      }
    } catch (error) {
      this.statusText = (error as Error).message || '刷新失败，请检查网络与地址';
    } finally {
      this.refreshing = false;
    }
  }

  private openArticle(article: ArticleItem): void {
    setCurrentArticle(article);
    this.navigateTo('pages/ArticleDetail');
  }

  private formatMeta(): string {
    const visibleCount: number = this.visibleArticles.length;
    if (this.selectedSourceIds.length > 0 || this.searchKeyword.trim().length > 0) {
      return `${this.sourceCount} 个源 · ${visibleCount}/${this.articles.length} 篇文章`;
    }
    return `${this.sourceCount} 个源 · ${this.articles.length} 篇文章`;
  }

  private hasSources(): boolean {
    return this.sourceCount > 0;
  }

  private navigateTo(url: string): void {
    try {
      router.pushUrl({ url });
    } catch (error) {
      this.statusText = (error as Error).message || '页面跳转失败';
    }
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

  private syncSelectedSources(): void {
    if (this.selectedSourceIds.length === 0) {
      return;
    }

    const nextSelected: string[] = [];
    for (let index = 0; index < this.selectedSourceIds.length; index += 1) {
      if (this.hasSource(this.selectedSourceIds[index])) {
        nextSelected.push(this.selectedSourceIds[index]);
      }
    }
    this.selectedSourceIds = nextSelected;
  }

  private hasSource(sourceId: string): boolean {
    for (let index = 0; index < this.sources.length; index += 1) {
      if (this.sources[index].id === sourceId) {
        return true;
      }
    }
    return false;
  }

  private matchesSourceFilter(sourceId: string): boolean {
    if (this.selectedSourceIds.length === 0) {
      return true;
    }

    for (let index = 0; index < this.selectedSourceIds.length; index += 1) {
      if (this.selectedSourceIds[index] === sourceId) {
        return true;
      }
    }
    return false;
  }

  private toggleSourceFilter(sourceId: string): void {
    const nextSelected: string[] = [];
    let found: boolean = false;

    for (let index = 0; index < this.selectedSourceIds.length; index += 1) {
      const currentId: string = this.selectedSourceIds[index];
      if (currentId === sourceId) {
        found = true;
      } else {
        nextSelected.push(currentId);
      }
    }

    if (!found) {
      nextSelected.push(sourceId);
    }

    this.selectedSourceIds = nextSelected;
    this.scheduleApplyArticleFilters();
  }

  private clearSourceFilters(): void {
    this.selectedSourceIds = [];
    this.scheduleApplyArticleFilters();
  }

  private selectedFilterBackground(): string {
    if (this.resolvedThemeMode === THEME_MODE_DARK) {
      return '#F0F2F4';
    }
    return '#1A1D21';
  }

  private selectedFilterTextColor(): string {
    if (this.resolvedThemeMode === THEME_MODE_DARK) {
      return '#111418';
    }
    return '#FFFFFF';
  }

  private isAllSourcesSelected(): boolean {
    return this.selectedSourceIds.length === 0;
  }

  private isFilterChipSelected(sourceId: string, clearAll: boolean): boolean {
    if (clearAll) {
      return this.isAllSourcesSelected();
    }
    return this.matchesSourceFilter(sourceId);
  }

  @Builder
  private SourceFilterChip(sourceId: string, label: string, clearAll: boolean) {
    Text(label)
      .fontSize(13)
      .fontColor(this.isFilterChipSelected(sourceId, clearAll) ? this.selectedFilterTextColor() : this.theme().textPrimary)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .backgroundColor(this.isFilterChipSelected(sourceId, clearAll) ? this.selectedFilterBackground() : this.theme().cardBackground)
      .borderRadius(16)
      .border({
        width: 1,
        color: this.isFilterChipSelected(sourceId, clearAll) ? this.selectedFilterBackground() : this.theme().borderColor
      })
      .onClick(() => {
        if (clearAll) {
          this.clearSourceFilters();
          return;
        }
        this.toggleSourceFilter(sourceId);
      })
  }

  @Builder
  private ArticleCard(article: ArticleItem) {
    Row({ space: 14 }) {
      if (article.imageUrl) {
        Image(article.imageUrl)
          .width(88)
          .height(88)
          .borderRadius(16)
          .objectFit(ImageFit.Cover)
          .backgroundColor(this.theme().softBackground)
      }

      Column({ space: 8 }) {
        Text(article.title)
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme().textPrimary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(article.summary || '点击进入原文阅读')
          .fontSize(13)
          .fontColor(this.theme().textSecondary)
          .lineHeight(20)
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Row({ space: 8 }) {
          Text(article.sourceTitle)
            .fontSize(11)
            .fontColor(this.theme().textSecondary)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(article.publishedAt || '时间未知')
            .fontSize(11)
            .fontColor(this.theme().textSecondary)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(this.theme().cardBackground)
    .borderRadius(20)
    .scale({
      x: this.pressedArticleId === article.id ? 0.985 : 1,
      y: this.pressedArticleId === article.id ? 0.985 : 1
    })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .shadow({ radius: 14, color: '#10000000', offsetY: 8 })
    .onTouch((event: TouchEvent) => {
      this.handleArticleTouch(article.id, event.type);
    })
    .onClick(() => {
      this.openArticle(article);
    })
  }

  @Builder
  private FloatingAddButton() {
    Text('+')
      .fontSize(28)
      .fontWeight(FontWeight.Medium)
      .fontColor(Color.White)
      .width(56)
      .height(56)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.theme().accent)
      .borderRadius(28)
      .scale({ x: this.fabPressed ? 0.94 : 1, y: this.fabPressed ? 0.94 : 1 })
      .animation({ duration: 120, curve: Curve.EaseOut })
      .shadow({ radius: 18, color: '#18000000', offsetY: 10 })
      .onTouch((event: TouchEvent) => {
        this.fabPressed = event.type === TouchType.Down;
      })
      .onClick(() => {
        this.navigateTo('pages/ImportSource');
      })
  }

  @Builder
  private ForumButton() {
    Stack() {
      Image(this.resolvedThemeMode === THEME_MODE_DARK ? $r('app.media.ic_forum_group_light') : $r('app.media.ic_forum_group'))
        .width(19)
        .height(19)
        .objectFit(ImageFit.Contain)
        .draggable(false)
    }
    .width(40)
    .height(40)
    .backgroundColor(this.theme().cardBackground)
    .borderRadius(20)
    .border({ width: 1, color: this.theme().borderColor })
    .onClick(() => {
      this.navigateTo('pages/Forum');
    })
  }

  @Builder
  private FavoritesButton() {
    Text('★')
      .fontSize(18)
      .fontColor(this.theme().textPrimary)
      .width(40)
      .height(40)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.theme().cardBackground)
      .borderRadius(20)
      .border({ width: 1, color: this.theme().borderColor })
      .onClick(() => {
        this.navigateTo('pages/Favorites');
      })
  }

  @Builder
  private SettingsButton() {
    Stack() {
      Image(this.resolvedThemeMode === THEME_MODE_DARK ? $r('app.media.ic_public_settings_filled_2') : $r('app.media.ic_public_settings_filled'))
        .width(18)
        .height(18)
        .objectFit(ImageFit.Contain)
        .draggable(false)
        .fillColor(this.theme().textPrimary)
    }
      .width(40)
    .height(40)
    .backgroundColor(this.theme().cardBackground)
    .borderRadius(20)
    .border({ width: 1, color: this.theme().borderColor })
    .onClick(() => {
      this.navigateTo('pages/Settings');
    })
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        Column({ space: 14 }) {
          Row() {
            Text('HMRSS')
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.theme().textPrimary)

            Blank()

            Row({ space: 8 }) {
              this.ForumButton()
              this.FavoritesButton()
              this.SettingsButton()
            }
          }
          .width('100%')

          Row({ space: 10 }) {
            TextInput({ text: this.searchKeyword, placeholder: '搜索文章标题、摘要或来源' })
              .layoutWeight(1)
              .height(48)
              .fontSize(14)
              .backgroundColor(this.theme().cardBackground)
              .borderRadius(16)
              .padding({ left: 14, right: 14 })
              .onChange((value: string) => {
                this.searchKeyword = value;
                this.scheduleApplyArticleFilters();
              })

            Text(this.refreshing ? '刷新中' : '刷新')
              .fontSize(14)
              .fontColor(Color.White)
              .padding({ left: 18, right: 18, top: 14, bottom: 14 })
              .backgroundColor(this.theme().accent)
              .borderRadius(16)
              .opacity(this.hasSources() ? 1 : 0.45)
              .onClick(() => {
                this.refreshAll();
              })
          }

          Row() {
            Text(this.formatMeta())
              .fontSize(13)
              .fontColor(this.theme().textSecondary)

            Blank()

            Text(this.statusText)
              .fontSize(12)
              .fontColor(this.theme().textSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')

          if (this.hasSources()) {
            Scroll() {
              Row({ space: 10 }) {
                this.SourceFilterChip('all_sources', '全部', true)

                ForEach(this.sources, (source: RssSource) => {
                  this.SourceFilterChip(source.id, source.title, false)
                }, (source: RssSource) => source.id)
              }
            }
            .width('100%')
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 20, bottom: 12 })

        Scroll() {
          Column({ space: 14 }) {
            if (!this.hasSources()) {
              Column({ space: 12 }) {
                Text('还没有 RSS 源')
                  .fontSize(20)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme().textPrimary)

                Text('点击右下角加号进入导入页，在那里添加和管理你的订阅源。')
                  .fontSize(13)
                  .fontColor(this.theme().textSecondary)
                  .lineHeight(20)
                  .textAlign(TextAlign.Center)
              }
              .width('100%')
              .padding(24)
              .backgroundColor(this.theme().cardBackground)
              .borderRadius(22)
            } else if (this.visibleArticles.length === 0) {
              Column({ space: 12 }) {
                Text('没有匹配文章')
                  .fontSize(20)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme().textPrimary)

                Text(this.selectedSourceIds.length > 0 ? '换个关键词，或调整上方源筛选后再试。' : '换个关键词，或刷新源后再试。')
                  .fontSize(13)
                  .fontColor(this.theme().textSecondary)
              }
              .width('100%')
              .padding(24)
              .backgroundColor(this.theme().cardBackground)
              .borderRadius(22)
            } else {
              ForEach(this.visibleArticles, (article: ArticleItem) => {
                this.ArticleCard(article)
              }, (article: ArticleItem) => article.id)
            }
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 92 })
        }
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.theme().pageBackground)

      Column() {
        this.FloatingAddButton()
      }
      .margin({ right: 20, bottom: 24 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme().pageBackground)
  }
}
