import { router } from '@kit.ArkUI';
import { RssSource } from '../RssService';
import { getSources, importSource as saveSource, refreshSource as reloadSource, removeSource as dropSource } from '../RssStore';
import { ThemePalette, applyThemeMode, getThemePalette, THEME_MODE_DARK, THEME_MODE_LIGHT } from '../Theme';
import { loadStoredThemeMode } from '../RssPersistence';

@Entry
@Component
struct ImportSource {
  @State private sourceUrl: string = '';
  @State private statusText: string = '';
  @State private importing: boolean = false;
  @State private pressedButton: boolean = false;
  @State private sources: RssSource[] = [];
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

  private navigateBack(): void {
    try {
      router.back();
    } catch (error) {
      this.statusText = (error as Error).message || '返回失败';
    }
  }

  private async importSource(): Promise<void> {
    if (this.importing) {
      return;
    }

    try {
      this.importing = true;
      this.statusText = '正在读取 RSS 源...';
      const source = await saveSource(this.sourceUrl);
      this.statusText = `已导入：${source.title}`;
      this.sourceUrl = '';
      this.reloadData();
    } catch (error) {
      this.statusText = (error as Error).message || '导入失败，请检查地址是否可访问';
    } finally {
      this.importing = false;
      this.pressedButton = false;
    }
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
    Column({ space: 12 }) {
      Column({ space: 6 }) {
        Text(source.title)
          .fontSize(17)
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
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
          .backgroundColor(this.theme().accentSoft)
          .borderRadius(14)
          .onClick(() => {
            this.refreshSource(source.id);
          })

        Text('删除')
          .fontSize(13)
          .fontColor(Color.White)
          .padding({ left: 14, right: 14, top: 10, bottom: 10 })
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
    .borderRadius(20)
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

          Column({ space: 8 }) {
            Text('导入源')
              .fontSize(28)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.theme().textPrimary)
          }
          .alignItems(HorizontalAlign.Start)

          Column({ space: 12 }) {
            TextInput({ text: this.sourceUrl, placeholder: 'https://example.com/rss.xml' })
              .height(52)
              .fontSize(15)
              .backgroundColor(this.theme().cardBackground)
              .borderRadius(18)
              .padding({ left: 16, right: 16 })
              .onChange((value: string) => {
                this.sourceUrl = value;
              })

            Text(this.importing ? '导入中' : '确认导入')
              .fontSize(15)
              .fontColor(Color.White)
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 16, bottom: 16 })
              .backgroundColor(this.theme().accent)
              .borderRadius(18)
              .scale({ x: this.pressedButton ? 0.985 : 1, y: this.pressedButton ? 0.985 : 1 })
              .animation({ duration: 120, curve: Curve.EaseOut })
              .onTouch((event: TouchEvent) => {
                this.pressedButton = event.type === TouchType.Down;
              })
              .onClick(() => {
                this.importSource();
              })

            if (this.statusText.length > 0) {
              Text(this.statusText)
                .fontSize(12)
                .fontColor(this.theme().textSecondary)
                .lineHeight(20)
            }
          }
          .padding(20)
          .backgroundColor(this.theme().softBackground)
          .borderRadius(24)

          Column({ space: 12 }) {
            Text('我的源')
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.theme().textPrimary)

            if (this.sources.length === 0) {
              Column({ space: 10 }) {
                Text('暂时还没有订阅源')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.theme().textPrimary)
              }
              .width('100%')
              .padding(18)
              .backgroundColor(this.theme().cardBackground)
              .borderRadius(20)
            } else {
              ForEach(this.sources, (source: RssSource) => {
                this.SourceCard(source)
              }, (source: RssSource) => source.id)
            }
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
  }
}
