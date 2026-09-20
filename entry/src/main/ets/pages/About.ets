import { router } from '@kit.ArkUI';
import { ThemePalette, applyThemeMode, getThemePalette, THEME_MODE_DARK, THEME_MODE_LIGHT } from '../Theme';
import { loadStoredThemeMode } from '../RssPersistence';

const APP_VERSION_NAME: string = '1.4.1';
const APP_VERSION_CODE: string = '1004001';
const APP_CREATOR: string = 'HMRSS安大鸿蒙开发小组';

@Entry
@Component
struct About {
  @State private resolvedThemeMode: string = THEME_MODE_LIGHT;

  aboutToAppear(): void {
    this.syncTheme();
  }

  onPageShow(): void {
    this.syncTheme();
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

  build() {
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

          Text('关于')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.theme().textPrimary)
            .width('100%')
            .textAlign(TextAlign.Start)

          Image($r('app.media.logo2'))
            .width(180)
            .height(180)
            .objectFit(ImageFit.Contain)
            .alignSelf(ItemAlign.Center)

          Column({ space: 8 }) {
            Text('懂文章，更懂你')
              .fontSize(14)
              .fontColor(this.theme().textSecondary)
              .textAlign(TextAlign.Center)
              .width('100%')
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)

          Column({ space: 12 }) {
            Text('应用信息')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme().textPrimary)

            Text(`版本号：${APP_VERSION_NAME} (${APP_VERSION_CODE})`)
              .fontSize(14)
              .fontColor(this.theme().textPrimary)

            Text(`开发人员：${APP_CREATOR}`)
              .fontSize(14)
              .fontColor(this.theme().textPrimary)
          }
          .width('100%')
          .padding(20)
          .alignItems(HorizontalAlign.Start)
          .backgroundColor(this.theme().cardBackground)
          .borderRadius(24)

          Column({ space: 12 }) {
            Text('更新日志')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme().textPrimary)

            Text('• 新增 RSS 源导入、源管理、首页搜索与分类筛选。')
              .fontSize(14)
              .fontColor(this.theme().textPrimary)
              .lineHeight(22)

            Text('• 新增阅读模式、收藏夹、设置页与关于页。')
              .fontSize(14)
              .fontColor(this.theme().textPrimary)
              .lineHeight(22)

            Text('• 新增 AI 服务，支持文章总结、翻译与 API Key 配置。')
              .fontSize(14)
              .fontColor(this.theme().textPrimary)
              .lineHeight(22)

            Text('• 优化主题切换、详情页布局与阅读模式文本提取速度。')
              .fontSize(14)
              .fontColor(this.theme().textPrimary)
              .lineHeight(22)

            Text('• 新增缓存与手动清理缓存功能，提升重复访问速度。')
              .fontSize(14)
              .fontColor(this.theme().textPrimary)
              .lineHeight(22)

            Text('• 新增收藏标签、标签筛选与按标签收藏文章的功能。')
              .fontSize(14)
              .fontColor(this.theme().textPrimary)
              .lineHeight(22)

            Text('• 收藏夹现已支持新建标签、按标签筛选，并在收藏时选择归类。')
              .fontSize(14)
              .fontColor(this.theme().textPrimary)
              .lineHeight(22)

            Text('• 收藏夹标签现已支持编辑模式，可紧凑地新建标签并快速删除标签。')
              .fontSize(14)
              .fontColor(this.theme().textPrimary)
              .lineHeight(22)

            Text('• 首页批量刷新已优化为快速策略，慢源不会再长时间拖住整体刷新。')
              .fontSize(14)
              .fontColor(this.theme().textPrimary)
              .lineHeight(22)

            Text('• AI 服务已切换到 SiliconFlow 平台，并支持共享 API Key 与紧凑模型切换。')
              .fontSize(14)
              .fontColor(this.theme().textPrimary)
              .lineHeight(22)
          }
          .width('100%')
          .padding(20)
          .alignItems(HorizontalAlign.Start)
          .backgroundColor(this.theme().cardBackground)
          .borderRadius(24)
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
  }
}
