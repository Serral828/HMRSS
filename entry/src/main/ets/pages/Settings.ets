import { router } from '@kit.ArkUI';
import { AiModelConfig, DEFAULT_SILICONFLOW_MODEL_ID } from '../AiModelConfig';
import { activateAiPlan, AiPlanAuthResult, AiPlanUser, loadAiPlanStatus, loginAiPlanAccount, registerAiPlanAccount } from '../AiPlanService';
import { clearReadableContentCache } from '../ArticleContentService';
import { AI_TRANSLATE_TO_CHINESE, AI_TRANSLATE_TO_ENGLISH, clearAiServiceCache } from '../AiSummaryService';
import { AI_SERVICE_MODE_PERSONAL, AI_SERVICE_MODE_PLAN, AiPlanAccount, clearStoredAiPlanAccount, loadStoredAiApiKey, loadStoredAiModelConfigs, loadStoredAiPlanAccount, loadStoredAiServiceMode, loadStoredAiTranslateLanguage, loadStoredSelectedAiModelId, loadStoredThemeMode, saveStoredAiApiKey, saveStoredAiModelConfigs, saveStoredAiPlanAccount, saveStoredAiServiceMode, saveStoredAiTranslateLanguage, saveStoredSelectedAiModelId, saveStoredThemeMode } from '../RssPersistence';
import { ThemePalette, applyThemeMode, getThemePalette, THEME_MODE_AUTO, THEME_MODE_DARK, THEME_MODE_LIGHT } from '../Theme';

@Entry
@Component
struct Settings {
  @State private themeMode: string = THEME_MODE_LIGHT;
  @State private resolvedThemeMode: string = THEME_MODE_LIGHT;
  @State private apiStatusText: string = '';
  @State private pressedMode: string = '';
  @State private pressedTranslateLanguage: string = '';
  @State private pressedModelConfigId: string = '';
  @State private apiKeyPressed: boolean = false;
  @State private modelSavePressed: boolean = false;
  @State private editModelPressed: boolean = false;
  @State private clearCachePressed: boolean = false;
  @State private apiKeyEditing: boolean = false;
  @State private modelEditMode: boolean = false;
  @State private apiKey: string = '';
  @State private aiServiceMode: string = AI_SERVICE_MODE_PERSONAL;
  @State private planEmail: string = '';
  @State private planPassword: string = '';
  @State private planToken: string = '';
  @State private planExpireAt: string = '';
  @State private planUsedCount: number = 0;
  @State private planVip: boolean = false;
  @State private planAuthPressed: boolean = false;
  @State private planLoginPressed: boolean = false;
  @State private planActivatePressed: boolean = false;
  @State private planLogoutPressed: boolean = false;
  @State private planBusy: boolean = false;
  @State private planPayDialogVisible: boolean = false;
  @State private planPayConfirmPressed: boolean = false;
  @State private planPayCancelPressed: boolean = false;
  @State private savedModelConfigs: AiModelConfig[] = [];
  @State private selectedModelConfigId: string = '';
  @State private newModelName: string = '';
  @State private translateLanguage: string = AI_TRANSLATE_TO_CHINESE;
  @State private cacheStatusText: string = '';

  aboutToAppear(): void {
    this.syncTheme();
  }

  onPageShow(): void {
    this.syncTheme();
  }

  private syncTheme(): void {
    this.themeMode = loadStoredThemeMode();
    this.apiKey = loadStoredAiApiKey();
    this.aiServiceMode = loadStoredAiServiceMode();
    this.syncPlanAccount(loadStoredAiPlanAccount());
    this.translateLanguage = loadStoredAiTranslateLanguage();
    this.apiKeyEditing = this.apiKey.trim().length === 0;
    this.resolvedThemeMode = applyThemeMode(this.themeMode);
    this.reloadModelConfigs();
  }

  private reloadModelConfigs(): void {
    this.savedModelConfigs = loadStoredAiModelConfigs();
    this.selectedModelConfigId = loadStoredSelectedAiModelId();

    if (this.savedModelConfigs.length === 0) {
      this.selectedModelConfigId = '';
      return;
    }

    if (!this.hasModelConfig(this.selectedModelConfigId)) {
      this.selectedModelConfigId = this.savedModelConfigs[0].id;
      saveStoredSelectedAiModelId(this.selectedModelConfigId);
    }
  }

  private theme(): ThemePalette {
    return getThemePalette(this.resolvedThemeMode);
  }

  private navigateBack(): void {
    try {
      router.back();
    } catch (error) {
      this.apiStatusText = (error as Error).message || '返回失败';
    }
  }

  private navigateTo(url: string): void {
    try {
      router.pushUrl({ url });
    } catch (error) {
      this.apiStatusText = (error as Error).message || '页面跳转失败';
    }
  }

  private selectThemeMode(mode: string): void {
    saveStoredThemeMode(mode);
    this.themeMode = mode;
    this.resolvedThemeMode = applyThemeMode(mode);
  }

  private saveApiKey(): void {
    this.apiKey = this.apiKey.trim();
    saveStoredAiApiKey(this.apiKey);
    clearAiServiceCache();
    this.apiStatusText = this.apiKey.trim().length ? 'SiliconFlow API Key 已保存' : 'SiliconFlow API Key 已清空';
    this.apiKeyEditing = this.apiKey.trim().length === 0;
    this.apiKeyPressed = false;
  }

  private syncPlanAccount(account: AiPlanAccount): void {
    this.planToken = account.token;
    this.planEmail = account.email;
    this.planExpireAt = account.expireAt;
    this.planUsedCount = account.usedCount;
    this.planVip = account.vip;
  }

  private savePlanUser(token: string, user: AiPlanUser): void {
    const account: AiPlanAccount = new AiPlanAccount();
    account.token = token;
    account.email = user.email.length > 0 ? user.email : this.planEmail.trim();
    account.expireAt = user.expireAt;
    account.usedCount = user.usedCount;
    account.vip = user.vip;
    saveStoredAiPlanAccount(account);
    this.syncPlanAccount(account);
  }

  private selectAiServiceMode(mode: string): void {
    this.aiServiceMode = mode === AI_SERVICE_MODE_PLAN ? AI_SERVICE_MODE_PLAN : AI_SERVICE_MODE_PERSONAL;
    saveStoredAiServiceMode(this.aiServiceMode);
    clearAiServiceCache();
  }

  private async registerPlanAccount(): Promise<void> {
    await this.submitPlanAuth(true);
  }

  private async loginPlanAccount(): Promise<void> {
    await this.submitPlanAuth(false);
  }

  private async submitPlanAuth(register: boolean): Promise<void> {
    if (this.planBusy) {
      return;
    }

    const email: string = this.planEmail.trim();
    if (!email.length || !this.planPassword.length) {
      this.apiStatusText = '请输入邮箱和密码';
      this.planAuthPressed = false;
      this.planLoginPressed = false;
      return;
    }

    try {
      this.planBusy = true;
      this.apiStatusText = register ? '正在注册套餐账号...' : '正在登录套餐账号...';
      const result: AiPlanAuthResult = register ? await registerAiPlanAccount(email, this.planPassword) : await loginAiPlanAccount(email, this.planPassword);
      this.savePlanUser(result.token, result.user);
      this.planPassword = '';
      this.apiStatusText = register ? '注册成功，已登录' : '登录成功';
      await this.refreshPlanStatus();
    } catch (error) {
      this.apiStatusText = (error as Error).message || '账号操作失败';
    } finally {
      this.planBusy = false;
      this.planAuthPressed = false;
      this.planLoginPressed = false;
    }
  }

  private async refreshPlanStatus(): Promise<void> {
    if (!this.planToken.length) {
      return;
    }

    const user: AiPlanUser = await loadAiPlanStatus(this.planToken);
    this.savePlanUser(this.planToken, user);
  }

  private async activatePlan(): Promise<void> {
    if (this.planBusy) {
      return;
    }

    if (!this.planToken.length) {
      this.apiStatusText = '请先注册或登录套餐账号';
      this.planActivatePressed = false;
      return;
    }

    try {
      this.planBusy = true;
      this.apiStatusText = '正在模拟支付并获取套餐...';
      const user: AiPlanUser = await activateAiPlan(this.planToken);
      this.savePlanUser(this.planToken, user);
      await this.refreshPlanStatus();
      this.apiStatusText = '包月套餐已开通';
      clearAiServiceCache();
    } catch (error) {
      this.apiStatusText = (error as Error).message || '获取套餐失败';
    } finally {
      this.planBusy = false;
      this.planActivatePressed = false;
    }
  }

  private showPlanPayDialog(): void {
    if (!this.planToken.length) {
      this.apiStatusText = '请先注册或登录套餐账号';
      this.planActivatePressed = false;
      return;
    }
    this.planPayDialogVisible = true;
    this.planActivatePressed = false;
  }

  private logoutPlanAccount(): void {
    clearStoredAiPlanAccount();
    this.syncPlanAccount(new AiPlanAccount());
    this.planPassword = '';
    this.apiStatusText = '套餐账号已退出';
    this.planLogoutPressed = false;
  }

  private planStatusSummary(): string {
    if (!this.planToken.length) {
      return '未登录';
    }
    if (this.planVip) {
      return `已开通至 ${this.formatPlanTime(this.planExpireAt)}`;
    }
    return '未开通';
  }

  private formatPlanTime(value: string): string {
    if (!value.length) {
      return '未知时间';
    }
    const date: Date = new Date(value);
    if (Number.isNaN(date.getTime())) {
      return value;
    }
    return `${date.getFullYear()}-${this.pad2(date.getMonth() + 1)}-${this.pad2(date.getDate())}`;
  }

  private pad2(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }

  private currentModelConfig(): AiModelConfig | null {
    if (this.savedModelConfigs.length === 0) {
      return null;
    }

    for (let index = 0; index < this.savedModelConfigs.length; index += 1) {
      if (this.savedModelConfigs[index].id === this.selectedModelConfigId) {
        return this.savedModelConfigs[index];
      }
    }

    return this.savedModelConfigs[0];
  }

  private currentModelSummary(): string {
    const currentConfig: AiModelConfig | null = this.currentModelConfig();
    if (currentConfig === null) {
      return '未配置模型';
    }
    return currentConfig.name;
  }

  private hasModelConfig(modelConfigId: string): boolean {
    for (let index = 0; index < this.savedModelConfigs.length; index += 1) {
      if (this.savedModelConfigs[index].id === modelConfigId) {
        return true;
      }
    }
    return false;
  }

  private isSelectedModelConfig(modelConfigId: string): boolean {
    return this.selectedModelConfigId === modelConfigId;
  }

  private selectModelConfig(modelConfigId: string): void {
    this.selectedModelConfigId = modelConfigId;
    saveStoredSelectedAiModelId(modelConfigId);
    clearAiServiceCache();
    const currentConfig: AiModelConfig | null = this.currentModelConfig();
    if (currentConfig !== null) {
      this.apiStatusText = `已切换到：${currentConfig.name}`;
    }
  }

  private saveModelConfig(): void {
    const normalizedName: string = this.newModelName.trim();
    const normalizedModelId: string = DEFAULT_SILICONFLOW_MODEL_ID;
    if (!normalizedName.length) {
      this.apiStatusText = '请输入模型名称';
      this.modelSavePressed = false;
      return;
    }

    const currentConfigs: AiModelConfig[] = loadStoredAiModelConfigs();
    if (currentConfigs.length > 0) {
      this.savedModelConfigs = currentConfigs;
    }

    const nextConfigs: AiModelConfig[] = [];
    let matchedConfigId: string = '';
    for (let index = 0; index < this.savedModelConfigs.length; index += 1) {
      const currentConfig: AiModelConfig = this.cloneModelConfig(this.savedModelConfigs[index]);
      if (currentConfig.name === normalizedName) {
        currentConfig.name = normalizedName;
        currentConfig.modelId = normalizedModelId;
        matchedConfigId = currentConfig.id;
      }
      nextConfigs.push(currentConfig);
    }

    if (matchedConfigId.length > 0) {
      saveStoredAiModelConfigs(nextConfigs);
      saveStoredSelectedAiModelId(matchedConfigId);
      clearAiServiceCache();
      this.savedModelConfigs = nextConfigs;
      this.selectedModelConfigId = matchedConfigId;
      this.newModelName = '';
      this.apiStatusText = '模型已存在，名称已更新并设为当前';
      this.modelSavePressed = false;
      return;
    }

    const newConfig: AiModelConfig = new AiModelConfig();
    newConfig.id = this.makeModelConfigId(`${normalizedName}|${normalizedModelId}`);
    newConfig.name = normalizedName;
    newConfig.modelId = normalizedModelId;
    nextConfigs.unshift(newConfig);

    saveStoredAiModelConfigs(nextConfigs);
    saveStoredSelectedAiModelId(newConfig.id);
    clearAiServiceCache();

    this.savedModelConfigs = nextConfigs;
    this.selectedModelConfigId = newConfig.id;
    this.newModelName = '';
    this.apiStatusText = `已保存并启用：${newConfig.name}`;
    this.modelSavePressed = false;
  }

  private toggleModelEditMode(): void {
    this.modelEditMode = !this.modelEditMode;
    this.editModelPressed = false;
  }

  private deleteModelConfig(modelConfigId: string): void {
    const nextConfigs: AiModelConfig[] = [];
    let removedName: string = '';

    for (let index = 0; index < this.savedModelConfigs.length; index += 1) {
      const currentConfig: AiModelConfig = this.savedModelConfigs[index];
      if (currentConfig.id === modelConfigId) {
        removedName = currentConfig.name;
        continue;
      }
      nextConfigs.push(this.cloneModelConfig(currentConfig));
    }

    if (!removedName.length) {
      this.apiStatusText = '未找到要删除的模型';
      return;
    }

    saveStoredAiModelConfigs(nextConfigs);

    if (this.selectedModelConfigId === modelConfigId) {
      if (nextConfigs.length > 0) {
        this.selectedModelConfigId = nextConfigs[0].id;
        saveStoredSelectedAiModelId(this.selectedModelConfigId);
        this.apiStatusText = `已删除模型：${removedName}，并切换到：${nextConfigs[0].name}`;
      } else {
        this.selectedModelConfigId = '';
        saveStoredSelectedAiModelId('');
        this.apiStatusText = `已删除模型：${removedName}`;
      }
    } else {
      this.apiStatusText = `已删除模型：${removedName}`;
    }

    clearAiServiceCache();
    this.savedModelConfigs = nextConfigs;
    if (nextConfigs.length === 0) {
      this.modelEditMode = false;
    }
  }

  private cloneModelConfig(modelConfig: AiModelConfig): AiModelConfig {
    const nextConfig: AiModelConfig = new AiModelConfig();
    nextConfig.id = modelConfig.id;
    nextConfig.name = modelConfig.name;
    nextConfig.modelId = modelConfig.modelId;
    return nextConfig;
  }

  private makeModelConfigId(seed: string): string {
    let hash: number = 0;
    for (let index = 0; index < seed.length; index += 1) {
      hash = ((hash << 5) - hash) + seed.charCodeAt(index);
      hash |= 0;
    }
    return `ai_model_${Math.abs(hash)}_${Date.now()}`;
  }

  private selectTranslateLanguage(language: string): void {
    this.translateLanguage = language;
    saveStoredAiTranslateLanguage(language);
  }

  private clearCaches(): void {
    clearReadableContentCache();
    clearAiServiceCache();
    this.cacheStatusText = '缓存已清理，后续首次打开阅读模式或首次调用 AI 会重新加载。';
    this.clearCachePressed = false;
  }

  private maskedApiKey(): string {
    const normalizedKey: string = this.apiKey.trim();
    if (!normalizedKey.length) {
      return '';
    }

    let masked: string = '';
    let index: number = 0;
    while (index < normalizedKey.length) {
      masked += '*';
      index += 1;
    }
    return masked;
  }

  private isSelected(mode: string): boolean {
    return this.themeMode === mode;
  }

  private translateLanguageLabel(language: string): string {
    if (language === AI_TRANSLATE_TO_ENGLISH) {
      return 'ENG';
    }
    return '中文';
  }

  private isTranslateLanguageSelected(language: string): boolean {
    return this.translateLanguage === language;
  }

  private isAiServiceModeSelected(mode: string): boolean {
    return this.aiServiceMode === mode;
  }

  @Builder
  private AiServiceModeOption(mode: string, label: string) {
    Text(label)
      .fontSize(13)
      .fontColor(this.isAiServiceModeSelected(mode) ? Color.White : this.theme().textPrimary)
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .padding({ top: 12, bottom: 12 })
      .backgroundColor(this.isAiServiceModeSelected(mode) ? this.theme().accent : this.theme().cardBackground)
      .borderRadius(14)
      .border({
        width: 1,
        color: this.isAiServiceModeSelected(mode) ? this.theme().accent : this.theme().borderColor
      })
      .onClick(() => {
        this.selectAiServiceMode(mode);
      })
  }

  @Builder
  private ThemeOption(mode: string) {
    Column() {
      if (mode === THEME_MODE_DARK) {
        Image((this.isSelected(mode) || this.resolvedThemeMode === THEME_MODE_DARK) ? $r('app.media.ic_theme_dark_light') : $r('app.media.ic_theme_dark'))
          .width(34)
          .height(34)
          .objectFit(ImageFit.Contain)
      } else if (mode === THEME_MODE_AUTO) {
        Image((this.isSelected(mode) || this.resolvedThemeMode === THEME_MODE_DARK) ? $r('app.media.ic_theme_auto_light') : $r('app.media.ic_theme_auto'))
          .width(34)
          .height(34)
          .objectFit(ImageFit.Contain)
      } else {
        Image((this.isSelected(mode) || this.resolvedThemeMode === THEME_MODE_DARK) ? $r('app.media.ic_theme_light_light') : $r('app.media.ic_theme_light'))
          .width(34)
          .height(34)
          .objectFit(ImageFit.Contain)
      }
    }
      .layoutWeight(1)
      .aspectRatio(1)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(this.isSelected(mode) ? this.theme().accent : this.theme().cardBackground)
      .borderRadius(14)
      .border({
        width: 1,
        color: this.isSelected(mode) ? this.theme().accent : this.theme().borderColor
      })
      .scale({
        x: this.pressedMode === mode ? 0.988 : 1,
        y: this.pressedMode === mode ? 0.988 : 1
      })
      .animation({ duration: 120, curve: Curve.EaseOut })
      .onTouch((event: TouchEvent) => {
        this.pressedMode = event.type === TouchType.Down ? mode : '';
      })
      .onClick(() => {
        this.selectThemeMode(mode);
      })
  }

  @Builder
  private TranslateLanguageOption(language: string) {
    Text(this.translateLanguageLabel(language))
      .fontSize(13)
      .fontColor(this.isTranslateLanguageSelected(language) ? Color.White : this.theme().textPrimary)
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .backgroundColor(this.isTranslateLanguageSelected(language) ? this.theme().accent : this.theme().cardBackground)
      .borderRadius(14)
      .border({
        width: 1,
        color: this.isTranslateLanguageSelected(language) ? this.theme().accent : this.theme().borderColor
      })
    .scale({
      x: this.pressedTranslateLanguage === language ? 0.988 : 1,
      y: this.pressedTranslateLanguage === language ? 0.988 : 1
    })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .onTouch((event: TouchEvent) => {
      this.pressedTranslateLanguage = event.type === TouchType.Down ? language : '';
    })
    .onClick(() => {
      this.selectTranslateLanguage(language);
    })
  }

  @Builder
  private ModelChip(modelConfig: AiModelConfig) {
    Text(modelConfig.name)
      .fontSize(13)
      .fontColor(this.isSelectedModelConfig(modelConfig.id) ? Color.White : this.theme().textPrimary)
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .backgroundColor(this.isSelectedModelConfig(modelConfig.id) ? this.theme().accent : this.theme().cardBackground)
      .borderRadius(14)
      .border({ width: 1, color: this.isSelectedModelConfig(modelConfig.id) ? this.theme().accent : this.theme().borderColor })
      .scale({ x: this.pressedModelConfigId === modelConfig.id ? 0.985 : 1, y: this.pressedModelConfigId === modelConfig.id ? 0.985 : 1 })
      .animation({ duration: 120, curve: Curve.EaseOut })
      .onTouch((event: TouchEvent) => {
        this.pressedModelConfigId = event.type === TouchType.Down ? modelConfig.id : '';
      })
      .onClick(() => {
        this.selectModelConfig(modelConfig.id);
      })
  }

  @Builder
  private EditableModelChip(modelConfig: AiModelConfig) {
    Stack({ alignContent: Alignment.TopEnd }) {
      Text(modelConfig.name)
        .fontSize(13)
        .fontColor(this.theme().textPrimary)
        .padding({ left: 14, right: 24, top: 10, bottom: 10 })
        .backgroundColor(this.theme().cardBackground)
        .borderRadius(14)
        .border({
          width: 1,
          color: this.isSelectedModelConfig(modelConfig.id) ? this.theme().accent : this.theme().borderColor
        })

      Text('×')
        .fontSize(10)
        .fontColor(Color.White)
        .width(16)
        .height(16)
        .textAlign(TextAlign.Center)
        .backgroundColor('#D94C4C')
        .borderRadius(8)
    }
    .scale({ x: this.pressedModelConfigId === modelConfig.id ? 0.985 : 1, y: this.pressedModelConfigId === modelConfig.id ? 0.985 : 1 })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .onTouch((event: TouchEvent) => {
      this.pressedModelConfigId = event.type === TouchType.Down ? modelConfig.id : '';
    })
    .onClick(() => {
      this.deleteModelConfig(modelConfig.id);
    })
  }

  build() {
    Stack() {
      Column() {
        Scroll() {
          Column({ space: 18 }) {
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

          Text('设置')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.theme().textPrimary)
            .width('100%')
            .textAlign(TextAlign.Start)

          Column({ space: 12 }) {
            Text('主题')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme().textPrimary)

            Row({ space: 12 }) {
              this.ThemeOption(THEME_MODE_LIGHT)
              this.ThemeOption(THEME_MODE_DARK)
              this.ThemeOption(THEME_MODE_AUTO)
            }
            .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Column({ space: 12 }) {
            Text('AI 服务')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme().textPrimary)

            Row({ space: 10 }) {
              this.AiServiceModeOption(AI_SERVICE_MODE_PERSONAL, '个人 API')
              this.AiServiceModeOption(AI_SERVICE_MODE_PLAN, '包月套餐')
            }
            .width('100%')

            if (this.aiServiceMode === AI_SERVICE_MODE_PLAN) {
              Column({ space: 10 }) {
                Row() {
                  Text(this.planToken.length > 0 ? this.planEmail : '套餐账号')
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(this.theme().textPrimary)

                  Blank()

                  if (this.planToken.length > 0) {
                    Text('退出')
                      .fontSize(12)
                      .fontColor(this.theme().textPrimary)
                      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                      .backgroundColor(this.theme().softBackground)
                      .borderRadius(10)
                      .scale({ x: this.planLogoutPressed ? 0.985 : 1, y: this.planLogoutPressed ? 0.985 : 1 })
                      .animation({ duration: 120, curve: Curve.EaseOut })
                      .onTouch((event: TouchEvent) => {
                        this.planLogoutPressed = event.type === TouchType.Down;
                      })
                      .onClick(() => {
                        this.logoutPlanAccount();
                      })
                  }
                }
                .width('100%')

                Text(this.planStatusSummary())
                  .fontSize(14)
                  .fontColor(this.theme().textPrimary)
                  .width('100%')

                if (this.planToken.length > 0) {
                  Text(`已使用 ${this.planUsedCount} 次`)
                    .fontSize(12)
                    .fontColor(this.theme().textSecondary)
                    .width('100%')
                } else {
                  TextInput({ text: this.planEmail, placeholder: '邮箱' })
                    .height(46)
                    .fontSize(14)
                    .backgroundColor(this.theme().softBackground)
                    .borderRadius(14)
                    .padding({ left: 14, right: 14 })
                    .onChange((value: string) => {
                      this.planEmail = value;
                    })

                  TextInput({ text: this.planPassword, placeholder: '密码' })
                    .height(46)
                    .fontSize(14)
                    .backgroundColor(this.theme().softBackground)
                    .borderRadius(14)
                    .padding({ left: 14, right: 14 })
                    .onChange((value: string) => {
                      this.planPassword = value;
                    })

                  Row({ space: 10 }) {
                    Text(this.planBusy ? '处理中' : '注册')
                      .fontSize(13)
                      .fontColor(Color.White)
                      .layoutWeight(1)
                      .textAlign(TextAlign.Center)
                      .padding({ top: 13, bottom: 13 })
                      .backgroundColor(this.theme().accent)
                      .borderRadius(14)
                      .scale({ x: this.planAuthPressed ? 0.985 : 1, y: this.planAuthPressed ? 0.985 : 1 })
                      .animation({ duration: 120, curve: Curve.EaseOut })
                      .onTouch((event: TouchEvent) => {
                        this.planAuthPressed = event.type === TouchType.Down;
                      })
                      .onClick(() => {
                        this.registerPlanAccount().catch(() => {
                        });
                      })

                    Text(this.planBusy ? '处理中' : '登录')
                      .fontSize(13)
                      .fontColor(this.theme().textPrimary)
                      .layoutWeight(1)
                      .textAlign(TextAlign.Center)
                      .padding({ top: 13, bottom: 13 })
                      .backgroundColor(this.theme().softBackground)
                      .borderRadius(14)
                      .scale({ x: this.planLoginPressed ? 0.985 : 1, y: this.planLoginPressed ? 0.985 : 1 })
                      .animation({ duration: 120, curve: Curve.EaseOut })
                      .onTouch((event: TouchEvent) => {
                        this.planLoginPressed = event.type === TouchType.Down;
                      })
                      .onClick(() => {
                        this.loginPlanAccount().catch(() => {
                        });
                      })
                  }
                  .width('100%')
                }

                Text(this.planBusy ? '处理中' : '获取包月套餐')
                  .fontSize(13)
                  .fontColor(Color.White)
                  .width('100%')
                  .textAlign(TextAlign.Center)
                  .padding({ top: 13, bottom: 13 })
                  .backgroundColor(this.theme().accent)
                  .borderRadius(14)
                  .opacity(this.planToken.length > 0 ? 1 : 0.48)
                  .scale({ x: this.planActivatePressed ? 0.985 : 1, y: this.planActivatePressed ? 0.985 : 1 })
                  .animation({ duration: 120, curve: Curve.EaseOut })
                  .onTouch((event: TouchEvent) => {
                    this.planActivatePressed = event.type === TouchType.Down;
                  })
                  .onClick(() => {
                    this.showPlanPayDialog();
                  })
              }
              .width('100%')
              .padding(16)
              .backgroundColor(this.theme().cardBackground)
              .borderRadius(20)
              .border({ width: 1, color: this.theme().borderColor })
            }

            if (this.aiServiceMode === AI_SERVICE_MODE_PERSONAL) {
            Column({ space: 10 }) {
              Row() {
                Text('共享 API Key')
                  .fontSize(15)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme().textPrimary)

                Blank()

                if (!this.apiKeyEditing && this.apiKey.trim().length > 0) {
                  Text('编辑')
                    .fontSize(12)
                    .fontColor(this.theme().textPrimary)
                    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
                    .backgroundColor(this.theme().softBackground)
                    .borderRadius(10)
                    .onClick(() => {
                      this.apiKeyEditing = true;
                      this.apiStatusText = '已进入 API 编辑模式';
                    })
                }
              }
              .width('100%')

              if (this.apiKeyEditing || this.apiKey.trim().length === 0) {
                Row({ space: 10 }) {
                  TextInput({ text: this.apiKey, placeholder: '填写 SiliconFlow API Key' })
                    .layoutWeight(1)
                    .height(46)
                    .fontSize(14)
                    .backgroundColor(this.theme().softBackground)
                    .borderRadius(14)
                    .padding({ left: 14, right: 14 })
                    .onChange((value: string) => {
                      this.apiKey = value;
                    })

                  Text('保存')
                    .fontSize(13)
                    .fontColor(Color.White)
                    .padding({ left: 16, right: 16, top: 13, bottom: 13 })
                    .backgroundColor(this.theme().accent)
                    .borderRadius(14)
                    .scale({ x: this.apiKeyPressed ? 0.985 : 1, y: this.apiKeyPressed ? 0.985 : 1 })
                    .animation({ duration: 120, curve: Curve.EaseOut })
                    .onTouch((event: TouchEvent) => {
                      this.apiKeyPressed = event.type === TouchType.Down;
                    })
                    .onClick(() => {
                      this.saveApiKey();
                    })
                }
                .width('100%')
              } else {
                Text(this.maskedApiKey())
                  .fontSize(14)
                  .fontColor(this.theme().textPrimary)
                  .width('100%')
                  .padding({ left: 14, right: 14, top: 13, bottom: 13 })
                  .backgroundColor(this.theme().softBackground)
                  .borderRadius(14)
              }

            }
            .width('100%')
            .padding(16)
            .backgroundColor(this.theme().cardBackground)
            .borderRadius(20)
            .border({ width: 1, color: this.theme().borderColor })
            }

            if (this.aiServiceMode === AI_SERVICE_MODE_PERSONAL) {
            Column({ space: 10 }) {
              Text('当前模型')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme().textPrimary)

              Text(this.currentModelSummary())
                .fontSize(14)
                .fontColor(this.theme().textPrimary)
                .width('100%')

              Row() {
                Text('快速切换')
                  .fontSize(13)
                  .fontColor(this.theme().textPrimary)

                Blank()

                Text(this.modelEditMode ? '完成' : '编辑')
                  .fontSize(13)
                  .fontColor(this.theme().textPrimary)
                  .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                  .backgroundColor(this.theme().softBackground)
                  .borderRadius(12)
                  .scale({ x: this.editModelPressed ? 0.985 : 1, y: this.editModelPressed ? 0.985 : 1 })
                  .animation({ duration: 120, curve: Curve.EaseOut })
                  .onTouch((event: TouchEvent) => {
                    this.editModelPressed = event.type === TouchType.Down;
                  })
                  .onClick(() => {
                    this.toggleModelEditMode();
                  })
              }
              .width('100%')

              if (this.savedModelConfigs.length === 0) {
                Text('还没有已保存模型，先在下方新建一个模型。')
                  .fontSize(13)
                  .fontColor(this.theme().textPrimary)
                  .width('100%')
              } else {
                Scroll() {
                  Row({ space: 10 }) {
                    ForEach(this.savedModelConfigs, (modelConfig: AiModelConfig) => {
                      if (this.modelEditMode) {
                        this.EditableModelChip(modelConfig)
                      } else {
                        this.ModelChip(modelConfig)
                      }
                    }, (modelConfig: AiModelConfig) => modelConfig.id)
                  }
                  .padding({ right: 20 })
                }
                .width('100%')
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Off)
              }

            }
            .width('100%')
            .padding(16)
            .backgroundColor(this.theme().cardBackground)
            .borderRadius(20)
            .border({ width: 1, color: this.theme().borderColor })
            }

            if (this.aiServiceMode === AI_SERVICE_MODE_PERSONAL) {
            Column({ space: 10 }) {
              Text('新增模型')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme().textPrimary)

              Row({ space: 10 }) {
                TextInput({ text: this.newModelName, placeholder: '模型名称，例如：日常总结模型' })
                  .layoutWeight(1)
                  .height(46)
                  .fontSize(14)
                  .backgroundColor(this.theme().softBackground)
                  .borderRadius(14)
                  .padding({ left: 14, right: 14 })
                  .onChange((value: string) => {
                    this.newModelName = value;
                  })

                Text('保存模型')
                  .fontSize(13)
                  .fontColor(Color.White)
                  .padding({ left: 16, right: 16, top: 13, bottom: 13 })
                  .backgroundColor(this.theme().accent)
                  .borderRadius(14)
                  .scale({ x: this.modelSavePressed ? 0.985 : 1, y: this.modelSavePressed ? 0.985 : 1 })
                  .animation({ duration: 120, curve: Curve.EaseOut })
                  .onTouch((event: TouchEvent) => {
                    this.modelSavePressed = event.type === TouchType.Down;
                  })
                  .onClick(() => {
                    this.saveModelConfig();
                  })
              }
              .width('100%')

            }
            .width('100%')
            .padding(16)
            .backgroundColor(this.theme().cardBackground)
            .borderRadius(20)
            .border({ width: 1, color: this.theme().borderColor })
            }

            Column({ space: 10 }) {
              Text('翻译目标语言')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme().textPrimary)
                .width('100%')

              Row({ space: 10 }) {
                this.TranslateLanguageOption(AI_TRANSLATE_TO_CHINESE)
                this.TranslateLanguageOption(AI_TRANSLATE_TO_ENGLISH)
              }
              .width('100%')
            }
            .width('100%')
            .padding(16)
            .backgroundColor(this.theme().cardBackground)
            .borderRadius(20)
            .border({ width: 1, color: this.theme().borderColor })

            if (this.apiStatusText.length > 0) {
              Text(this.apiStatusText)
                .fontSize(12)
                .fontColor(this.theme().textSecondary)
                .lineHeight(18)
                .width('100%')
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Column({ space: 12 }) {
            Text('缓存')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme().textPrimary)

            Text('清理缓存')
              .fontSize(14)
              .fontColor(Color.White)
              .padding({ left: 18, right: 18, top: 14, bottom: 14 })
              .backgroundColor(this.theme().accent)
              .borderRadius(16)
              .scale({ x: this.clearCachePressed ? 0.985 : 1, y: this.clearCachePressed ? 0.985 : 1 })
              .animation({ duration: 120, curve: Curve.EaseOut })
              .onTouch((event: TouchEvent) => {
                this.clearCachePressed = event.type === TouchType.Down;
              })
              .onClick(() => {
                this.clearCaches();
              })

            if (this.cacheStatusText.length > 0) {
              Text(this.cacheStatusText)
                .fontSize(12)
                .fontColor(this.theme().textSecondary)
                .lineHeight(18)
                .width('100%')
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)

          Column({ space: 10 }) {
            Text('关于')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme().textPrimary)

            Row() {
              Column({ space: 4 }) {
                Text('查看版本信息与更新日志')
                  .fontSize(14)
                  .fontColor(this.theme().textPrimary)
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('进入')
                .fontSize(13)
                .fontColor(this.theme().textPrimary)
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .backgroundColor(this.theme().softBackground)
                .borderRadius(12)
            }
            .width('100%')
            .padding(18)
            .backgroundColor(this.theme().cardBackground)
            .borderRadius(20)
            .onClick(() => {
              this.navigateTo('pages/About');
            })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(20)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.theme().pageBackground)

      if (this.planPayDialogVisible) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor('#66000000')
            .onClick(() => {
              this.planPayDialogVisible = false;
            })

          Column({ space: 14 }) {
            Text('确认支付')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.theme().textPrimary)
              .width('100%')

            Text('模拟支付 9.9 元获取一个月包月套餐')
              .fontSize(14)
              .fontColor(this.theme().textPrimary)
              .lineHeight(22)
              .width('100%')

            Row({ space: 10 }) {
              Text('取消')
                .fontSize(14)
                .fontColor(this.theme().textPrimary)
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .padding({ top: 12, bottom: 12 })
                .backgroundColor(this.theme().softBackground)
                .borderRadius(14)
                .scale({ x: this.planPayCancelPressed ? 0.985 : 1, y: this.planPayCancelPressed ? 0.985 : 1 })
                .animation({ duration: 120, curve: Curve.EaseOut })
                .onTouch((event: TouchEvent) => {
                  this.planPayCancelPressed = event.type === TouchType.Down;
                })
                .onClick(() => {
                  this.planPayDialogVisible = false;
                  this.planPayCancelPressed = false;
                })

              Text(this.planBusy ? '处理中' : '确认支付')
                .fontSize(14)
                .fontColor(Color.White)
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .padding({ top: 12, bottom: 12 })
                .backgroundColor(this.theme().accent)
                .borderRadius(14)
                .scale({ x: this.planPayConfirmPressed ? 0.985 : 1, y: this.planPayConfirmPressed ? 0.985 : 1 })
                .animation({ duration: 120, curve: Curve.EaseOut })
                .onTouch((event: TouchEvent) => {
                  this.planPayConfirmPressed = event.type === TouchType.Down;
                })
                .onClick(() => {
                  this.planPayDialogVisible = false;
                  this.planPayConfirmPressed = false;
                  this.activatePlan().catch(() => {
                  });
                })
            }
            .width('100%')
          }
          .width('82%')
          .padding(20)
          .backgroundColor(this.theme().cardBackground)
          .borderRadius(22)
        }
        .width('100%')
        .height('100%')
      }
    }
      .width('100%')
      .height('100%')
  }
}
