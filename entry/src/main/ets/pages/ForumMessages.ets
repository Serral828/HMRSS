import { router } from '@kit.ArkUI';
import { ForumMessage, ForumUser, loadForumMessages } from '../ForumService';
import { ForumAccount, loadStoredForumAccount, loadStoredThemeMode } from '../RssPersistence';
import { ThemePalette, applyThemeMode, getThemePalette, THEME_MODE_DARK, THEME_MODE_LIGHT } from '../Theme';

@Entry
@Component
struct ForumMessages {
  @State private resolvedThemeMode: string = THEME_MODE_LIGHT;
  @State private token: string = '';
  @State private messages: ForumMessage[] = [];
  @State private statusText: string = '正在加载消息...';
  @State private loading: boolean = false;

  aboutToAppear(): void {
    this.syncTheme();
    const account: ForumAccount = loadStoredForumAccount();
    this.token = account.token;
    this.loadMessages().catch(() => {
    });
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

  private async loadMessages(): Promise<void> {
    if (!this.token.length) {
      this.statusText = '请先在 RSS 论坛登录账号';
      return;
    }
    try {
      this.loading = true;
      this.messages = await loadForumMessages(this.token);
      this.statusText = this.messages.length > 0 ? `共 ${this.messages.length} 条消息` : '暂时没有别人给你的帖子评论';
    } catch (error) {
      this.statusText = (error as Error).message || '加载消息失败';
    } finally {
      this.loading = false;
    }
  }

  private userDisplayName(user: ForumUser): string {
    if (user.username.length > 0) {
      return user.username;
    }
    return user.email.length > 0 ? user.email : 'RSS 用户';
  }

  private formatTime(value: string): string {
    if (!value.length) {
      return '';
    }
    const date: Date = new Date(value);
    if (Number.isNaN(date.getTime())) {
      return value;
    }
    return `${date.getMonth() + 1}-${date.getDate()} ${this.pad2(date.getHours())}:${this.pad2(date.getMinutes())}`;
  }

  private pad2(value: number): string {
    return value < 10 ? `0${value}` : `${value}`;
  }

  @Builder
  private Avatar(size: number) {
    Image($r('app.media.ic_forum_avatar_default'))
      .width(size)
      .height(size)
      .objectFit(ImageFit.Contain)
  }

  @Builder
  private MessageCard(message: ForumMessage) {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        this.Avatar(34)
        Column({ space: 3 }) {
          Text(`${this.userDisplayName(message.commenter)} 评论了你的帖子`)
            .fontSize(14)
            .fontColor(this.theme().textPrimary)
            .fontWeight(FontWeight.Medium)
            .width('100%')
          Text(this.formatTime(message.createdAt))
            .fontSize(11)
            .fontColor(this.theme().textSecondary)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      Text(message.postTitle)
        .fontSize(13)
        .fontColor(this.theme().textSecondary)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Text(message.content)
        .fontSize(14)
        .fontColor(this.theme().textPrimary)
        .lineHeight(22)
        .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor(this.theme().cardBackground)
    .borderRadius(16)
    .border({ width: 1, color: this.theme().borderColor })
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Image(this.resolvedThemeMode === THEME_MODE_DARK ? $r('app.media.ic_public_back_light') : $r('app.media.ic_public_back_dark'))
          .width(40)
          .height(40)
          .padding(8)
          .objectFit(ImageFit.Contain)
          .onClick(() => {
            this.navigateBack();
          })

        Text('论坛消息')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.theme().textPrimary)
          .layoutWeight(1)

        Text(this.loading ? '加载中' : '刷新')
          .fontSize(13)
          .fontColor(this.theme().textPrimary)
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .backgroundColor(this.theme().softBackground)
          .borderRadius(12)
          .onClick(() => {
            this.loadMessages().catch(() => {
            });
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })

      Scroll() {
        Column({ space: 14 }) {
          Text(this.statusText)
            .fontSize(12)
            .fontColor(this.theme().textSecondary)
            .width('100%')

          ForEach(this.messages, (message: ForumMessage) => {
            this.MessageCard(message)
          }, (message: ForumMessage) => `${message.id}`)
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 30 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.theme().pageBackground)
  }
}
