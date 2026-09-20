import { router } from '@kit.ArkUI';
import { pasteboard } from '@kit.BasicServicesKit';
import { webview } from '@kit.ArkWeb';
import { AiModelConfig } from '../AiModelConfig';
import { AiPlanTextResult, summarizeArticleByPlanWithUsage, translateArticleByPlanWithUsage } from '../AiPlanService';
import { FAVORITE_TAG_DEFAULT_ID, FavoriteTag } from '../FavoriteData';
import { ArticleItem } from '../RssService';
import { createFavoriteTag, getCurrentArticle, getFavoriteTags, isFavoriteArticle, removeFavoriteArticle, saveFavoriteArticle } from '../RssStore';
import { ThemePalette, applyThemeMode, getThemePalette, THEME_MODE_DARK, THEME_MODE_LIGHT } from '../Theme';
import { AI_SERVICE_MODE_PLAN, AiPlanAccount, loadStoredActiveAiModelConfig, loadStoredAiApiKey, loadStoredAiPlanAccount, loadStoredAiServiceMode, loadStoredAiTranslateLanguage, loadStoredThemeMode, saveStoredAiPlanAccount } from '../RssPersistence';
import { AI_TRANSLATE_TO_CHINESE, AI_TRANSLATE_TO_ENGLISH, summarizeArticle, translateArticle } from '../AiSummaryService';
import { ArticleReadableContent, loadReadableArticle, splitTextToParagraphs } from '../ArticleContentService';
import { TextToSpeechService } from '../TextToSpeechService';

const ARTICLE_VIEW_WEB: string = 'web';
const ARTICLE_VIEW_READER: string = 'reader';

@Entry
@Component
struct ArticleDetail {
  private controller: webview.WebviewController = new webview.WebviewController();
  private readableLoadTask: Promise<void> | null = null;
  private speechService: TextToSpeechService = new TextToSpeechService();
  @State private article: ArticleItem | null = null;
  @State private resolvedThemeMode: string = THEME_MODE_LIGHT;
  @State private articleViewMode: string = ARTICLE_VIEW_WEB;
  @State private readableContent: ArticleReadableContent = new ArticleReadableContent();
  @State private translatedParagraphs: string[] = [];
  @State private readerLoading: boolean = false;
  @State private readerStatusText: string = '阅读模式会提取正文文本，便于沉浸阅读与翻译。';
  @State private aiPanelExpanded: boolean = false;
  @State private aiSummary: string = '';
  @State private aiTranslation: string = '';
  @State private aiTranslationLanguage: string = '';
  @State private showingTranslation: boolean = false;
  @State private aiLoading: boolean = false;
  @State private aiStatusText: string = '点击按钮生成 AI 服务内容';
  @State private aiPressed: boolean = false;
  @State private aiTranslatePressed: boolean = false;
  @State private aiTogglePressed: boolean = false;
  @State private favorite: boolean = false;
  @State private favoritePressed: boolean = false;
  @State private favoriteDialogVisible: boolean = false;
  @State private favoriteTags: FavoriteTag[] = [];
  @State private selectedFavoriteTagId: string = FAVORITE_TAG_DEFAULT_ID;
  @State private newFavoriteTagName: string = '';
  @State private favoriteDialogStatusText: string = '选择收藏标签，或新建一个标签后收藏。';
  @State private favoriteConfirmPressed: boolean = false;
  @State private translateLanguage: string = AI_TRANSLATE_TO_CHINESE;
  @State private ttsSpeaking: boolean = false;
  @State private ttsPressed: boolean = false;
  @State private sharePressed: boolean = false;
  @State private shareStatusText: string = '';

  aboutToAppear(): void {
    this.syncTheme();
    this.article = getCurrentArticle();
    this.favorite = this.article !== null ? isFavoriteArticle(this.article.id) : false;
    this.favoriteTags = getFavoriteTags();
    this.translateLanguage = loadStoredAiTranslateLanguage();
    this.articleViewMode = ARTICLE_VIEW_WEB;
    this.readableContent = new ArticleReadableContent();
    this.translatedParagraphs = [];
    this.readableLoadTask = null;
    this.readerLoading = false;
    this.readerStatusText = '阅读模式会提取正文文本，便于沉浸阅读与翻译。';
    this.aiPanelExpanded = false;
    this.aiSummary = '';
    this.aiTranslation = '';
    this.aiTranslationLanguage = '';
    this.showingTranslation = false;
    this.aiStatusText = '点击按钮生成 AI 服务内容';
    this.favoriteDialogVisible = false;
    this.selectedFavoriteTagId = this.favoriteTags.length > 0 ? this.favoriteTags[0].id : FAVORITE_TAG_DEFAULT_ID;
    this.newFavoriteTagName = '';
    this.favoriteDialogStatusText = '选择收藏标签，或新建一个标签后收藏。';
    this.ttsSpeaking = false;
    this.ttsPressed = false;
    this.sharePressed = false;
    this.shareStatusText = '';
    this.preloadReadableContent();
  }

  onPageShow(): void {
    this.syncTheme();
    const nextTranslateLanguage: string = loadStoredAiTranslateLanguage();
    if (this.translateLanguage !== nextTranslateLanguage) {
      this.translateLanguage = nextTranslateLanguage;
      this.aiTranslation = '';
      this.aiTranslationLanguage = '';
      this.translatedParagraphs = [];
      this.showingTranslation = false;
    }
  }

  aboutToDisappear(): void {
    this.speechService.release();
  }

  private syncTheme(): void {
    this.resolvedThemeMode = applyThemeMode(loadStoredThemeMode());
  }

  private theme(): ThemePalette {
    return getThemePalette(this.resolvedThemeMode);
  }

  private navigateBack(): void {
    try {
      router.back();
    } catch (error) {
    }
  }

  private preparedAiArticleContent(): string {
    if (this.readableContent.paragraphs.length === 0) {
      return '';
    }

    let content: string = '';
    for (let index = 0; index < this.readableContent.paragraphs.length; index += 1) {
      const paragraph: string = this.readableContent.paragraphs[index].trim();
      if (!paragraph.length) {
        continue;
      }
      if (content.length > 0) {
        content += '\n\n';
      }
      content += paragraph;
    }
    return content;
  }

  private preparedSpeechArticleContent(): string {
    const paragraphs: string[] = this.currentReaderParagraphs();
    if (paragraphs.length > 0) {
      return this.joinParagraphs(paragraphs);
    }

    if (this.readableContent.paragraphs.length > 0) {
      return this.joinParagraphs(this.readableContent.paragraphs);
    }

    if (this.article !== null) {
      const fallbackParts: string[] = [];
      if (this.article.title.trim().length > 0) {
        fallbackParts.push(this.article.title.trim());
      }
      if (this.article.summary.trim().length > 0) {
        fallbackParts.push(this.article.summary.trim());
      }
      return this.joinParagraphs(fallbackParts);
    }

    return '';
  }

  private joinParagraphs(paragraphs: string[]): string {
    let content: string = '';
    for (let index = 0; index < paragraphs.length; index += 1) {
      const paragraph: string = paragraphs[index].trim();
      if (!paragraph.length) {
        continue;
      }
      if (content.length > 0) {
        content += '\n\n';
      }
      content += paragraph;
    }
    return content;
  }

  private async generateAiSummary(): Promise<void> {
    if (this.aiLoading || this.article === null) {
      return;
    }

    try {
      this.aiLoading = true;
      this.aiStatusText = '正在生成文章总结...';
      await this.ensureReadableContentLoaded();
      const preparedContent: string = this.preparedAiArticleContent();
      if (loadStoredAiServiceMode() === AI_SERVICE_MODE_PLAN) {
        const token: string = loadStoredAiPlanAccount().token;
        if (!token.length) {
          throw new Error('请先在设置页登录套餐账号');
        }
        const result: AiPlanTextResult = await summarizeArticleByPlanWithUsage(token, this.article, preparedContent);
        this.savePlanUsageCount(result.usedCount);
        this.aiSummary = this.formatAiSummary(result.text);
      } else {
        const activeModelConfig: AiModelConfig | null = loadStoredActiveAiModelConfig();
        const apiKey: string = loadStoredAiApiKey();
        this.aiSummary = this.formatAiSummary(await summarizeArticle(
          this.article,
          activeModelConfig,
          apiKey,
          preparedContent
        ));
      }
      this.aiStatusText = '文章总结已生成';
      this.aiPanelExpanded = true;
    } catch (error) {
      this.aiStatusText = (error as Error).message || 'AI 服务失败';
    } finally {
      this.aiLoading = false;
      this.aiPressed = false;
    }
  }

  private async generateAiTranslation(): Promise<void> {
    if (this.aiLoading || this.article === null) {
      return;
    }

    if (this.hasCurrentTranslation()) {
      this.showingTranslation = !this.showingTranslation;
      this.articleViewMode = ARTICLE_VIEW_READER;
      this.aiPanelExpanded = true;
      this.aiStatusText = this.showingTranslation ? `正在显示${this.translateLanguageLabel()}译文` : '正在显示原文';
      this.aiTranslatePressed = false;
      return;
    }

    try {
      this.aiLoading = true;
      this.aiStatusText = `正在翻译为${this.translateLanguageLabel()}...`;
      await this.ensureReadableContentLoaded();
      const preparedContent: string = this.preparedAiArticleContent();
      if (loadStoredAiServiceMode() === AI_SERVICE_MODE_PLAN) {
        const token: string = loadStoredAiPlanAccount().token;
        if (!token.length) {
          throw new Error('请先在设置页登录套餐账号');
        }
        const result: AiPlanTextResult = await translateArticleByPlanWithUsage(token, this.article, this.translateLanguage, preparedContent);
        this.savePlanUsageCount(result.usedCount);
        this.aiTranslation = this.formatAiSummary(result.text);
      } else {
        const activeModelConfig: AiModelConfig | null = loadStoredActiveAiModelConfig();
        const apiKey: string = loadStoredAiApiKey();
        this.aiTranslation = this.formatAiSummary(await translateArticle(
          this.article,
          activeModelConfig,
          apiKey,
          this.translateLanguage,
          preparedContent
        ));
      }
      this.translatedParagraphs = splitTextToParagraphs(this.aiTranslation);
      this.aiTranslationLanguage = this.translateLanguage;
      this.showingTranslation = true;
      this.aiStatusText = `${this.translateLanguageLabel()}翻译已生成`;
      this.aiPanelExpanded = true;
      this.articleViewMode = ARTICLE_VIEW_READER;
    } catch (error) {
      this.aiStatusText = (error as Error).message || 'AI 服务失败';
    } finally {
      this.aiLoading = false;
      this.aiTranslatePressed = false;
    }
  }

  private async toggleSpeech(): Promise<void> {
    if (this.ttsSpeaking) {
      this.speechService.stop();
      this.ttsSpeaking = false;
      this.ttsPressed = false;
      return;
    }

    try {
      if (this.readableContent.paragraphs.length === 0) {
        try {
          await this.ensureReadableContentLoaded();
        } catch (error) {
        }
      }

      const speechText: string = this.preparedSpeechArticleContent();
      this.ttsSpeaking = true;
      await this.speechService.speakArticleText(speechText);
      this.ttsSpeaking = false;
    } catch (error) {
      this.ttsSpeaking = false;
    } finally {
      this.ttsPressed = false;
    }
  }

  private async shareArticle(): Promise<void> {
    if (this.article === null) {
      return;
    }

    const shareText: string = this.buildShareText();
    if (!shareText.length) {
      this.shareStatusText = '当前文章没有可复制的网址';
      this.sharePressed = false;
      return;
    }

    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, shareText);
      const systemPasteboard: pasteboard.SystemPasteboard = pasteboard.getSystemPasteboard();
      await systemPasteboard.setData(data);
      this.shareStatusText = '文章标题和网址已复制';
    } catch (error) {
      this.shareStatusText = (error as Error).message || '复制失败';
    } finally {
      this.sharePressed = false;
    }
  }

  private buildShareText(): string {
    if (this.article === null) {
      return '';
    }

    const title: string = this.article.title.trim();
    const link: string = this.article.link.trim();
    if (!link.length) {
      return '';
    }
    if (!title.length) {
      return link;
    }
    return `${title}\n${link}`;
  }

  private savePlanUsageCount(usedCount: number): void {
    if (usedCount <= 0) {
      return;
    }
    const account: AiPlanAccount = loadStoredAiPlanAccount();
    account.usedCount = usedCount;
    saveStoredAiPlanAccount(account);
  }

  private formatAiSummary(rawText: string): string {
    let text: string = rawText;
    text = text.replace(/\r/g, '');
    text = text.replace(/^#{1,6}\s*/gm, '');
    text = text.replace(/\*\*(.*?)\*\*/g, '$1');
    text = text.replace(/__(.*?)__/g, '$1');
    text = text.replace(/`([^`]+)`/g, '$1');
    text = text.replace(/^\s*[-*+]\s+/gm, '• ');
    text = text.replace(/^\s*\d+\.\s+/gm, '• ');
    text = text.replace(/\n{3,}/g, '\n\n');
    return text.trim();
  }

  private toggleFavorite(): void {
    if (this.article === null) {
      return;
    }

    if (this.favorite) {
      removeFavoriteArticle(this.article.id);
      this.favorite = false;
      this.favoritePressed = false;
      return;
    }

    this.favoriteTags = getFavoriteTags();
    this.selectedFavoriteTagId = this.favoriteTags.length > 0 ? this.favoriteTags[0].id : FAVORITE_TAG_DEFAULT_ID;
    this.newFavoriteTagName = '';
    this.favoriteDialogStatusText = '选择收藏标签，或新建一个标签后收藏。';
    this.favoriteDialogVisible = true;
    this.favoritePressed = false;
  }

  private confirmFavoriteWithTag(): void {
    if (this.article === null) {
      return;
    }

    let targetTagId: string = this.selectedFavoriteTagId;
    const normalizedTagName: string = this.newFavoriteTagName.trim();
    if (normalizedTagName.length > 0) {
      const tag: FavoriteTag = createFavoriteTag(normalizedTagName);
      targetTagId = tag.id;
      this.favoriteTags = getFavoriteTags();
    }

    saveFavoriteArticle(this.article, targetTagId);
    this.favorite = true;
    this.selectedFavoriteTagId = targetTagId;
    this.newFavoriteTagName = '';
    this.favoriteDialogVisible = false;
    this.favoriteConfirmPressed = false;
  }

  private isFavoriteTagSelected(tagId: string): boolean {
    return this.selectedFavoriteTagId === tagId;
  }

  @Builder
  private FavoriteTagChip(tag: FavoriteTag) {
    Text(tag.name)
      .fontSize(13)
      .fontColor(this.isFavoriteTagSelected(tag.id) ? Color.White : this.theme().textPrimary)
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .backgroundColor(this.isFavoriteTagSelected(tag.id) ? this.theme().accent : this.theme().cardBackground)
      .borderRadius(14)
      .border({ width: 1, color: this.isFavoriteTagSelected(tag.id) ? this.theme().accent : this.theme().borderColor })
      .onClick(() => {
        this.selectedFavoriteTagId = tag.id;
      })
  }

  private translateLanguageLabel(): string {
    if (this.translateLanguage === AI_TRANSLATE_TO_ENGLISH) {
      return '英文';
    }
    return '中文';
  }

  private hasCurrentTranslation(): boolean {
    return this.translatedParagraphs.length > 0 && this.aiTranslationLanguage === this.translateLanguage;
  }

  private isTranslateButtonActive(): boolean {
    return this.aiTranslatePressed || this.showingTranslation;
  }

  private shouldUseLightTranslateIcon(): boolean {
    return this.isTranslateButtonActive() || this.resolvedThemeMode === THEME_MODE_DARK;
  }

  private isViewSwitchButtonActive(): boolean {
    return this.articleViewMode === ARTICLE_VIEW_READER;
  }

  private shouldUseLightViewSwitchIcon(): boolean {
    return this.isViewSwitchButtonActive() || this.resolvedThemeMode === THEME_MODE_DARK;
  }

  private shouldUseLightShareIcon(): boolean {
    return this.sharePressed || this.resolvedThemeMode === THEME_MODE_DARK;
  }

  private shouldUseLightTtsIcon(): boolean {
    return this.ttsSpeaking || this.resolvedThemeMode === THEME_MODE_DARK;
  }

  @Builder
  private TranslateIcon() {
    if (this.translateLanguage === AI_TRANSLATE_TO_ENGLISH) {
      if (this.shouldUseLightTranslateIcon()) {
        Image($r('app.media.ic_translate_to_english_light'))
          .width(20)
          .height(20)
          .objectFit(ImageFit.Contain)
      } else {
        Image($r('app.media.ic_translate_to_english'))
          .width(20)
          .height(20)
          .objectFit(ImageFit.Contain)
      }
    } else {
      if (this.shouldUseLightTranslateIcon()) {
        Image($r('app.media.ic_translate_to_chinese_light'))
          .width(20)
          .height(20)
          .objectFit(ImageFit.Contain)
      } else {
        Image($r('app.media.ic_translate_to_chinese'))
          .width(20)
          .height(20)
          .objectFit(ImageFit.Contain)
      }
    }
  }

  private async switchArticleView(mode: string): Promise<void> {
    this.articleViewMode = mode;
    if (mode === ARTICLE_VIEW_READER) {
      await this.ensureReadableContentLoaded();
    }
  }

  private async toggleArticleView(): Promise<void> {
    if (this.articleViewMode === ARTICLE_VIEW_WEB) {
      await this.switchArticleView(ARTICLE_VIEW_READER);
    } else {
      await this.switchArticleView(ARTICLE_VIEW_WEB);
    }
  }

  private async ensureReadableContentLoaded(): Promise<void> {
    if (this.article === null || this.readableContent.paragraphs.length > 0) {
      return;
    }

    if (this.readableLoadTask !== null) {
      await this.readableLoadTask;
      return;
    }

    this.readableLoadTask = (async () => {
      try {
        this.readerLoading = true;
        this.readerStatusText = '正在提取正文内容...';
        this.readableContent = await loadReadableArticle(this.article as ArticleItem);
        this.readerStatusText = '阅读模式已就绪。';
      } catch (error) {
        this.readerStatusText = (error as Error).message || '正文提取失败';
      } finally {
        this.readerLoading = false;
        this.readableLoadTask = null;
      }
    })();

    await this.readableLoadTask;
  }

  private preloadReadableContent(): void {
    if (this.article === null || this.readerLoading || this.readableContent.paragraphs.length > 0) {
      return;
    }

    this.ensureReadableContentLoaded().catch(() => {
    });
  }

  private currentReaderParagraphs(): string[] {
    if (this.showingTranslation && this.translatedParagraphs.length > 0) {
      return this.translatedParagraphs;
    }
    return this.readableContent.paragraphs;
  }

  @Builder
  private ArticleViewIcon() {
    if (this.shouldUseLightViewSwitchIcon()) {
      Image($r('app.media.ic_article_view_switch_light'))
        .width(21)
        .height(21)
        .objectFit(ImageFit.Contain)
    } else {
      Image($r('app.media.ic_article_view_switch'))
        .width(21)
        .height(21)
        .objectFit(ImageFit.Contain)
    }
  }

  @Builder
  private ShareIcon() {
    if (this.shouldUseLightShareIcon()) {
      Image($r('app.media.ic_article_share_light'))
        .width(21)
        .height(21)
        .objectFit(ImageFit.Contain)
    } else {
      Image($r('app.media.ic_article_share'))
        .width(21)
        .height(21)
        .objectFit(ImageFit.Contain)
    }
  }

  @Builder
  private TtsIcon() {
    if (this.ttsSpeaking) {
      Image(this.shouldUseLightTtsIcon() ? $r('app.media.ic_tts_pause_light') : $r('app.media.ic_tts_pause'))
        .width(21)
        .height(21)
        .objectFit(ImageFit.Contain)
    } else {
      Image(this.shouldUseLightTtsIcon() ? $r('app.media.ic_tts_play_light') : $r('app.media.ic_tts_play'))
        .width(21)
        .height(21)
        .objectFit(ImageFit.Contain)
    }
  }

  build() {
    Stack() {
      if (this.article) {
        Column() {
          Column({ space: 10 }) {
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

              Row({ space: 8 }) {
                Column() {
                  this.ArticleViewIcon()
                }
                  .width(40)
                  .height(40)
                  .justifyContent(FlexAlign.Center)
                  .alignItems(HorizontalAlign.Center)
                  .backgroundColor(this.isViewSwitchButtonActive() ? this.theme().accent : this.theme().softBackground)
                  .borderRadius(20)
                  .scale({ x: this.readerLoading ? 0.985 : 1, y: this.readerLoading ? 0.985 : 1 })
                  .animation({ duration: 120, curve: Curve.EaseOut })
                  .onClick(() => {
                    this.toggleArticleView().catch(() => {
                    });
                  })

                Column() {
                  this.TtsIcon()
                }
                  .width(40)
                  .height(40)
                  .justifyContent(FlexAlign.Center)
                  .alignItems(HorizontalAlign.Center)
                  .backgroundColor(this.ttsSpeaking ? this.theme().accent : this.theme().softBackground)
                  .borderRadius(20)
                  .scale({ x: this.ttsPressed ? 0.985 : 1, y: this.ttsPressed ? 0.985 : 1 })
                  .animation({ duration: 120, curve: Curve.EaseOut })
                  .onTouch((event: TouchEvent) => {
                    this.ttsPressed = event.type === TouchType.Down;
                  })
                  .onClick(() => {
                    this.toggleSpeech().catch(() => {
                    });
                  })

                Column() {
                  this.ShareIcon()
                }
                  .width(40)
                  .height(40)
                  .justifyContent(FlexAlign.Center)
                  .alignItems(HorizontalAlign.Center)
                  .backgroundColor(this.sharePressed ? this.theme().accent : this.theme().softBackground)
                  .borderRadius(20)
                  .scale({ x: this.sharePressed ? 0.94 : 1, y: this.sharePressed ? 0.94 : 1 })
                  .animation({ duration: 100, curve: Curve.EaseOut })
                  .onTouch((event: TouchEvent) => {
                    this.sharePressed = event.type === TouchType.Down;
                  })
                  .onClick(() => {
                    this.shareArticle().catch(() => {
                    });
                  })
              }
              .padding({ right: 10 })

              Text(this.favorite ? '★' : '☆')
                .fontSize(20)
                .fontColor(this.favorite ? this.theme().textPrimary : this.theme().textSecondary)
                .width(40)
                .height(40)
                .textAlign(TextAlign.Center)
                .backgroundColor(this.theme().softBackground)
                .borderRadius(20)
                .scale({ x: this.favoritePressed ? 0.94 : 1, y: this.favoritePressed ? 0.94 : 1 })
                .animation({ duration: 100, curve: Curve.EaseOut })
                .onTouch((event: TouchEvent) => {
                  this.favoritePressed = event.type === TouchType.Down;
                })
                .onClick(() => {
                  this.toggleFavorite();
                })
            }
            .width('100%')

            if (this.shareStatusText.length > 0) {
              Text(this.shareStatusText)
                .fontSize(11)
                .fontColor(this.theme().textSecondary)
                .width('100%')
                .textAlign(TextAlign.End)
                .padding({ right: 50 })
            }
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 14, bottom: 12 })
          .backgroundColor(this.theme().cardBackground)

          Column({ space: 8 }) {
            Row({ space: 8 }) {
              Text('AI 服务')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme().textPrimary)

              Blank()

              Text(this.aiLoading ? '生成中' : '总结')
                .fontSize(11)
                .fontColor(Color.White)
                .padding({ left: 10, right: 10, top: 7, bottom: 7 })
                .backgroundColor(this.theme().accent)
                .borderRadius(11)
                .scale({ x: this.aiPressed ? 0.985 : 1, y: this.aiPressed ? 0.985 : 1 })
                .animation({ duration: 120, curve: Curve.EaseOut })
                .opacity(this.aiLoading ? 0.72 : 1)
                .onTouch((event: TouchEvent) => {
                  this.aiPressed = event.type === TouchType.Down;
                })
                .onClick(() => {
                  this.generateAiSummary().catch(() => {
                  });
                })

              Column() {
                this.TranslateIcon()
              }
                .width(34)
                .height(34)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .backgroundColor(this.isTranslateButtonActive() ? this.theme().accent : this.theme().cardBackground)
                .borderRadius(11)
                .border({ width: 1, color: this.isTranslateButtonActive() ? this.theme().accent : this.theme().borderColor })
                .scale({ x: this.aiTranslatePressed ? 0.985 : 1, y: this.aiTranslatePressed ? 0.985 : 1 })
                .animation({ duration: 120, curve: Curve.EaseOut })
                .opacity(this.aiLoading ? 0.72 : 1)
                .onTouch((event: TouchEvent) => {
                  this.aiTranslatePressed = event.type === TouchType.Down;
                })
                .onClick(() => {
                  this.generateAiTranslation().catch(() => {
                  });
                })

              Text(this.aiPanelExpanded ? '收起' : '展开')
                .fontSize(12)
                .fontColor(this.theme().textPrimary)
                .padding({ left: 10, right: 10, top: 7, bottom: 7 })
                .backgroundColor(this.theme().cardBackground)
                .borderRadius(11)
                .border({ width: 1, color: this.theme().borderColor })
                .scale({ x: this.aiTogglePressed ? 0.985 : 1, y: this.aiTogglePressed ? 0.985 : 1 })
                .animation({ duration: 120, curve: Curve.EaseOut })
                .onTouch((event: TouchEvent) => {
                  this.aiTogglePressed = event.type === TouchType.Down;
                })
                .onClick(() => {
                  this.aiPanelExpanded = !this.aiPanelExpanded;
                  this.aiTogglePressed = false;
                })
            }
            .width('100%')

            if (this.aiPanelExpanded || this.aiLoading || this.aiSummary.length > 0) {
              Text(this.aiStatusText)
                .fontSize(11)
                .fontColor(this.theme().textSecondary)
                .maxLines(this.aiPanelExpanded ? 3 : 1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%')
            }

            if (this.aiPanelExpanded) {
              Scroll() {
                Column({ space: 14 }) {
                  if (this.aiSummary.length > 0) {
                    Column({ space: 8 }) {
                      Text('总结')
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(this.theme().textSecondary)

                      Text(this.aiSummary)
                        .fontSize(14)
                        .fontColor(this.theme().textPrimary)
                        .lineHeight(24)
                        .width('100%')
                    }
                    .width('100%')
                    .alignItems(HorizontalAlign.Start)
                  }

                  if (this.aiSummary.length === 0) {
                    Text('AI 服务可以基于文章标题、摘要以及抓取到的正文内容生成总结；点击“开始翻译”后，阅读模式会直接显示译文。')
                      .fontSize(13)
                      .fontColor(this.theme().textSecondary)
                      .lineHeight(20)
                      .width('100%')
                  }
                }
                .width('100%')
              }
              .width('100%')
              .constraintSize({ maxHeight: 220 })
              .scrollBar(BarState.Auto)
            }
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 12, bottom: this.aiPanelExpanded ? 14 : 10 })
          .backgroundColor(this.theme().softBackground)

          if (this.articleViewMode === ARTICLE_VIEW_WEB) {
            Web({
              src: this.article?.link || 'about:blank',
              controller: this.controller
            })
              .width('100%')
              .layoutWeight(1)
          } else {
            if (this.readerLoading) {
              Column() {
                Text('正在准备阅读模式内容...')
                  .fontSize(14)
                  .fontColor(this.theme().textSecondary)
              }
              .width('100%')
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
              .backgroundColor(this.theme().cardBackground)
            } else {
              Scroll() {
                Column({ space: 14 }) {
                  if (this.currentReaderParagraphs().length === 0) {
                    Text(this.readerStatusText)
                      .fontSize(14)
                      .fontColor(this.theme().textSecondary)
                      .lineHeight(24)
                      .width('100%')
                  } else {
                    ForEach(this.currentReaderParagraphs(), (paragraph: string, index: number) => {
                      Text(paragraph)
                        .fontSize(15)
                        .fontColor(this.theme().textPrimary)
                        .lineHeight(27)
                        .textAlign(TextAlign.Start)
                        .width('100%')
                    }, (paragraph: string, index: number) => `${index}_${paragraph.slice(0, 24)}`)
                  }
                }
                .width('100%')
                .padding({ left: 18, right: 18, top: 14, bottom: 40 })
              }
              .width('100%')
              .layoutWeight(1)
              .scrollBar(BarState.Auto)
              .backgroundColor(this.theme().cardBackground)
            }
          }
        }
        .width('100%')
        .height('100%')
      } else {
        Column({ space: 12 }) {
          Text('当前没有可阅读的文章')
            .fontSize(20)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.theme().textPrimary)

          Text('请从首页文章列表重新进入。')
            .fontSize(13)
            .fontColor(this.theme().textSecondary)

          Text('返回')
            .fontSize(14)
            .fontColor(Color.White)
            .padding({ left: 18, right: 18, top: 12, bottom: 12 })
            .backgroundColor(this.theme().accent)
            .borderRadius(16)
            .onClick(() => {
              this.navigateBack();
            })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      }

      if (this.favoriteDialogVisible) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor('#66000000')
            .onClick(() => {
              this.favoriteDialogVisible = false;
            })

          Column({ space: 14 }) {
            Text('加入收藏夹')
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme().textPrimary)
              .width('100%')

            Text(this.favoriteDialogStatusText)
              .fontSize(12)
              .fontColor(this.theme().textSecondary)
              .lineHeight(18)
              .width('100%')

            Scroll() {
              Row({ space: 10 }) {
                ForEach(this.favoriteTags, (tag: FavoriteTag) => {
                  this.FavoriteTagChip(tag)
                }, (tag: FavoriteTag) => tag.id)
              }
              .padding({ right: 20 })
            }
            .width('100%')
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)

            TextInput({ text: this.newFavoriteTagName, placeholder: '或输入新标签名称' })
              .height(48)
              .fontSize(14)
              .backgroundColor(this.theme().cardBackground)
              .borderRadius(16)
              .padding({ left: 14, right: 14 })
              .onChange((value: string) => {
                this.newFavoriteTagName = value;
              })

            Row({ space: 10 }) {
              Text('取消')
                .fontSize(14)
                .fontColor(this.theme().textPrimary)
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .padding({ top: 14, bottom: 14 })
                .backgroundColor(this.theme().softBackground)
                .borderRadius(16)
                .onClick(() => {
                  this.favoriteDialogVisible = false;
                })

              Text('确认收藏')
                .fontSize(14)
                .fontColor(Color.White)
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .padding({ top: 14, bottom: 14 })
                .backgroundColor(this.theme().accent)
                .borderRadius(16)
                .scale({ x: this.favoriteConfirmPressed ? 0.985 : 1, y: this.favoriteConfirmPressed ? 0.985 : 1 })
                .animation({ duration: 120, curve: Curve.EaseOut })
                .onTouch((event: TouchEvent) => {
                  this.favoriteConfirmPressed = event.type === TouchType.Down;
                })
                .onClick(() => {
                  this.confirmFavoriteWithTag();
                })
            }
            .width('100%')
          }
          .width('84%')
          .padding(20)
          .backgroundColor(this.theme().pageBackground)
          .borderRadius(24)
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme().pageBackground)
  }
}
