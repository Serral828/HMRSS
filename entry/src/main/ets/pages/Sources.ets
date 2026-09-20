import { router } from '@kit.ArkUI';
import { getSources, refreshSource as reloadSource, removeSource as dropSource } from '../RssStore';
import { RssSource } from '../RssService';
import { ThemePalette, applyThemeMode, getThemePalette, THEME_MODE_DARK, THEME_MODE_LIGHT } from '../Theme';
import { loadStoredThemeMode } from '../RssPersistence';

@Entry
@Component
struct Sources {
  @State private sources: RssSource[] = [];
  @State private statusText: string = '可在这里刷新或删除已导入的源。';
  @State private workingSourceId: string = '';
  @State private pressedSourceId: string = '';
  @State private resolvedThemeMode: string = THEME_MODE_LIGHT;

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
    this.sources = getSources();
  }

  private async refreshSource(sourceId: string): Promise<void> {
    try {
      this.workingSourceId = sourceId;
      this.statusText = '正在刷新 RSS 源...';
      const updated = await reloadSource(sourceId);
      this.reloadData();
      this.statusText = `已更新：${updated.title}`;
    } catch (error) {
      this.statusText = (error as Error).message || '刷新失败';
    } finally {
      this.workingSourceId = '';
    }
  }

  private removeSource(sourceId: string): void {
    dropSource(sourceId);
    this.reloadData();
    this.statusText = 'RSS 源已移除。';
  }

  private formatTime(timestamp: number): string {
    if (!timestamp) {
      return '尚未刷新';
    }
    const date = new Date(timestamp);
    const month = `${date.getMonth() + 1}`;
    const day = `${date.getDate()}`;
    const hour = `${date.getHours()}`.padStart(2, '0');
    const minute = `${date.getMinutes()}`.padStart(2, '0');
    return `${month}/${day} ${hour}:${minute}`;
  }

  @Builder
  private SourceCard(source: RssSource) {
    Column({ space: 14 }) {
      Column({ space: 6 }) {
        Text(source.title)
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.theme().textPrimary)
          .maxLines(2)

        Text(source.url)
          .fontSize(12)
          .fontColor(this.theme().textSecondary)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(`${source.articleCount} 篇文章 · ${this.formatTime(source.lastFetchedAt)}`)
          .fontSize(11)
          .fontColor(this.theme().textSecondary)
      }
      .alignItems(HorizontalAlign.Start)

      Row({ space: 10 }) {
        Text(this.workingSourceId === source.id ? '刷新中' : '刷新')
          .fontSize(13)
          .fontColor(this.theme().textPrimary)
          .padding({ left: 16, right: 16, top: 10, bottom: 10 })
          .backgroundColor(this.theme().accentSoft)
          .borderRadius(14)
          .onClick(() => {
            this.refreshSource(source.id);
          })

        Text('删除')
          .fontSize(13)
          .fontColor(Color.White)
          .padding({ left: 16, right: 16, top: 10, bottom: 10 })
          .backgroundColor(this.theme().danger)
          .borderRadius(14)
          .onClick(() => {
            this.removeSource(source.id);
          })
      }
    }
    .width('100%')
    .padding(18)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.theme().cardBackground)
    .borderRadius(22)
    .scale({
      x: this.pressedSourceId === source.id ? 0.988 : 1,
      y: this.pressedSourceId === source.id ? 0.988 : 1
    })
    .animation({ duration: 120, curve: Curve.EaseOut })
    .shadow({ radius: 14, color: '#10000000', offsetY: 8 })
    .onTouch((event: TouchEvent) => {
      this.pressedSourceId = event.type === TouchType.Down ? source.id : '';
    })
  }

  build() {
    Column() {
      Column({ space: 18 }) {
        Row() {
          Image(this.resolvedThemeMode === THEME_MODE_DARK ? $r('app.media.ic_public_back_light') : $r('app.media.ic_public_back_dark'))
            .width(40)
            .height(40)
            .padding(8)
            .objectFit(ImageFit.Contain)
            .onClick(() => {
              router.back();
            })

          Blank()

          Text('新增')
            .fontSize(14)
            .fontColor(this.theme().textPrimary)
            .onClick(() => {
              router.pushUrl({ url: 'pages/ImportSource' });
            })
        }
        .width('100%')

        Column({ space: 8 }) {
          Text('我的源')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.theme().textPrimary)

          Text(this.statusText)
            .fontSize(13)
            .fontColor(this.theme().textSecondary)
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: 10 })

      Scroll() {
        Column({ space: 14 }) {
          if (this.sources.length === 0) {
            Column({ space: 12 }) {
              Text('还没有已保存的源')
                .fontSize(20)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.theme().textPrimary)

              Text('点击右上角“新增”去导入一个 RSS 地址。')
                .fontSize(13)
                .fontColor(this.theme().textSecondary)
            }
            .width('100%')
            .padding(24)
            .backgroundColor(this.theme().cardBackground)
            .borderRadius(22)
          } else {
            ForEach(this.sources, (source: RssSource) => {
              this.SourceCard(source)
            }, (source: RssSource) => source.id)
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 8, bottom: 24 })
      }
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme().pageBackground)
  }
}
