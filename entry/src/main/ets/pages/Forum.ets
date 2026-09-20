import { router } from '@kit.ArkUI';
import { createForumComment, createForumPost, ForumAuthResult, ForumComment, ForumPost, ForumUser, loadForumComments, loadForumPosts, loadForumProfile, loginForumAccount, registerForumAccount, saveForumProfile, voteForumPost } from '../ForumService';
import { AiPlanAccount, clearStoredForumAccount, ForumAccount, loadStoredAiPlanAccount, loadStoredForumAccount, loadStoredThemeMode, saveStoredForumAccount } from '../RssPersistence';
import { ThemePalette, applyThemeMode, getThemePalette, THEME_MODE_DARK, THEME_MODE_LIGHT } from '../Theme';

@Entry
@Component
struct Forum {
  @State private resolvedThemeMode: string = THEME_MODE_LIGHT;
  @State private token: string = '';
  @State private email: string = '';
  @State private username: string = '';
  @State private avatar: string = '';
  @State private password: string = '';
  @State private profileReady: boolean = false;
  @State private profileDialogVisible: boolean = false;
  @State private posts: ForumPost[] = [];
  @State private comments: ForumComment[] = [];
  @State private selectedPostId: number = 0;
  @State private newPostTitle: string = '';
  @State private newPostContent: string = '';
  @State private newCommentContent: string = '';
  @State private statusText: string = '正在进入 RSS 论坛...';
  @State private busy: boolean = false;
  @State private publishPressed: boolean = false;

  aboutToAppear(): void {
    this.syncTheme();
    this.loadLocalAccount();
    this.enterForum().catch(() => {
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

  private loadLocalAccount(): void {
    const forumAccount: ForumAccount = loadStoredForumAccount();
    this.token = forumAccount.token;
    this.email = forumAccount.email;
    this.username = forumAccount.username;
    this.avatar = forumAccount.avatar;

    if (!this.token.length) {
      const planAccount: AiPlanAccount = loadStoredAiPlanAccount();
      if (planAccount.token.length > 0) {
        this.token = planAccount.token;
        this.email = planAccount.email;
      }
    }
  }

  private async enterForum(): Promise<void> {
    if (!this.token.length) {
      this.profileDialogVisible = true;
      this.statusText = '请先创建论坛账号';
      return;
    }

    try {
      this.busy = true;
      const user: ForumUser = await loadForumProfile(this.token);
      this.syncUser(user);
      if (!user.username.length) {
        this.profileDialogVisible = true;
        this.statusText = '请设置论坛用户名';
        return;
      }
      this.profileReady = true;
      await this.refreshPosts();
    } catch (error) {
      this.token = '';
      this.saveLocalAccount();
      this.profileDialogVisible = true;
      this.statusText = (error as Error).message || '进入论坛失败，请重新登录';
    } finally {
      this.busy = false;
    }
  }

  private syncUser(user: ForumUser): void {
    if (user.email.length > 0) {
      this.email = user.email;
    }
    this.username = user.username;
    this.avatar = user.avatar;
    this.saveLocalAccount();
  }

  private saveLocalAccount(): void {
    const account: ForumAccount = new ForumAccount();
    account.token = this.token;
    account.email = this.email;
    account.username = this.username;
    account.avatar = this.avatar;
    saveStoredForumAccount(account);
  }

  private async submitProfile(): Promise<void> {
    if (this.busy) {
      return;
    }

    const normalizedUsername: string = this.username.trim();
    if (!normalizedUsername.length) {
      this.statusText = '请输入用户名';
      return;
    }

    try {
      this.busy = true;
      if (!this.token.length) {
        const email: string = this.email.trim();
        if (!email.length || this.password.length < 6) {
          this.statusText = '请输入邮箱和至少 6 位密码';
          return;
        }
        const authResult: ForumAuthResult = await registerForumAccount(email, this.password);
        this.token = authResult.token;
        this.email = authResult.user.email;
      }

      const user: ForumUser = await saveForumProfile(this.token, normalizedUsername, this.avatar);
      this.syncUser(user);
      this.password = '';
      this.profileReady = true;
      this.profileDialogVisible = false;
      this.statusText = '欢迎来到 RSS 论坛';
      await this.refreshPosts();
    } catch (error) {
      this.statusText = (error as Error).message || '保存论坛资料失败';
    } finally {
      this.busy = false;
    }
  }

  private async loginForum(): Promise<void> {
    if (this.busy) {
      return;
    }
    const email: string = this.email.trim();
    if (!email.length || !this.password.length) {
      this.statusText = '请输入邮箱和密码';
      return;
    }
    try {
      this.busy = true;
      const result: ForumAuthResult = await loginForumAccount(email, this.password);
      this.token = result.token;
      this.email = result.user.email;
      this.syncUser(result.user);
      this.password = '';
      if (!this.username.length) {
        this.profileDialogVisible = true;
        this.statusText = '登录成功，请设置论坛用户名';
        return;
      }
      this.profileReady = true;
      this.profileDialogVisible = false;
      await this.refreshPosts();
    } catch (error) {
      this.statusText = (error as Error).message || '登录失败';
    } finally {
      this.busy = false;
    }
  }

  private logoutForum(): void {
    clearStoredForumAccount();
    this.token = '';
    this.email = '';
    this.username = '';
    this.avatar = '';
    this.password = '';
    this.profileReady = false;
    this.profileDialogVisible = true;
    this.posts = [];
    this.comments = [];
    this.selectedPostId = 0;
    this.newPostTitle = '';
    this.newPostContent = '';
    this.newCommentContent = '';
    this.statusText = '已退出论坛账号';
  }

  private navigateTo(url: string): void {
    try {
      router.pushUrl({ url });
    } catch (error) {
      this.statusText = (error as Error).message || '页面跳转失败';
    }
  }

  private async refreshPosts(): Promise<void> {
    if (!this.token.length) {
      this.profileDialogVisible = true;
      return;
    }
    this.posts = await loadForumPosts(this.token);
    if (this.posts.length === 0) {
      this.statusText = '还没有帖子，发布第一条 RSS 讨论吧';
    } else {
      this.statusText = `共 ${this.posts.length} 条讨论`;
    }
  }

  private async publishPost(): Promise<void> {
    if (this.busy || !this.profileReady) {
      return;
    }
    try {
      this.busy = true;
      await createForumPost(this.token, this.newPostTitle, this.newPostContent);
      this.newPostTitle = '';
      this.newPostContent = '';
      this.statusText = '帖子已发布';
      await this.refreshPosts();
    } catch (error) {
      this.statusText = (error as Error).message || '发布失败';
    } finally {
      this.busy = false;
      this.publishPressed = false;
    }
  }

  private async votePost(post: ForumPost, value: number): Promise<void> {
    if (!this.token.length) {
      return;
    }
    const nextValue: number = post.myVote === value ? 0 : value;
    await voteForumPost(this.token, post.id, nextValue);
    await this.refreshPosts();
  }

  private async toggleComments(postId: number): Promise<void> {
    if (this.selectedPostId === postId) {
      this.selectedPostId = 0;
      this.comments = [];
      return;
    }
    this.selectedPostId = postId;
    this.comments = await loadForumComments(this.token, postId);
  }

  private async publishComment(): Promise<void> {
    if (!this.selectedPostId || !this.newCommentContent.trim().length) {
      return;
    }
    await createForumComment(this.token, this.selectedPostId, this.newCommentContent);
    this.newCommentContent = '';
    this.comments = await loadForumComments(this.token, this.selectedPostId);
    await this.refreshPosts();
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
  private LikeAction(post: ForumPost) {
    Row({ space: 5 }) {
      Image(post.myVote === 1 || this.resolvedThemeMode === THEME_MODE_DARK ? $r('app.media.ic_forum_thumb_up_light') : $r('app.media.ic_forum_thumb_up'))
        .width(16)
        .height(16)
        .objectFit(ImageFit.Contain)
      Text(`${post.likes}`)
        .fontSize(12)
        .fontColor(post.myVote === 1 ? Color.White : this.theme().textPrimary)
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .backgroundColor(post.myVote === 1 ? this.theme().accent : this.theme().softBackground)
    .borderRadius(10)
  }

  @Builder
  private DislikeAction(post: ForumPost) {
    Row({ space: 5 }) {
      Image(post.myVote === -1 || this.resolvedThemeMode === THEME_MODE_DARK ? $r('app.media.ic_forum_thumb_down_light') : $r('app.media.ic_forum_thumb_down'))
        .width(16)
        .height(16)
        .objectFit(ImageFit.Contain)
      Text(`${post.dislikes}`)
        .fontSize(12)
        .fontColor(post.myVote === -1 ? Color.White : this.theme().textPrimary)
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .backgroundColor(post.myVote === -1 ? this.theme().accent : this.theme().softBackground)
    .borderRadius(10)
  }

  @Builder
  private CommentAction(post: ForumPost) {
    Row({ space: 5 }) {
      Image(this.selectedPostId === post.id || this.resolvedThemeMode === THEME_MODE_DARK ? $r('app.media.ic_forum_comments_light') : $r('app.media.ic_forum_comments'))
        .width(16)
        .height(16)
        .objectFit(ImageFit.Contain)
      Text(`${post.commentCount}`)
        .fontSize(12)
        .fontColor(this.selectedPostId === post.id ? Color.White : this.theme().textPrimary)
    }
    .padding({ left: 10, right: 10, top: 6, bottom: 6 })
    .backgroundColor(this.selectedPostId === post.id ? this.theme().accent : this.theme().softBackground)
    .borderRadius(10)
  }

  @Builder
  private LogoutButton() {
    Stack() {
      Image(this.resolvedThemeMode === THEME_MODE_DARK ? $r('app.media.ic_forum_logout_light') : $r('app.media.ic_forum_logout'))
        .width(18)
        .height(18)
        .objectFit(ImageFit.Contain)
        .draggable(false)
    }
    .width(40)
    .height(40)
    .backgroundColor(this.theme().softBackground)
    .borderRadius(20)
    .onClick(() => {
      this.logoutForum();
    })
  }

  @Builder
  private MessageButton() {
    Stack() {
      Image(this.resolvedThemeMode === THEME_MODE_DARK ? $r('app.media.ic_forum_message_light') : $r('app.media.ic_forum_message'))
        .width(18)
        .height(18)
        .objectFit(ImageFit.Contain)
        .draggable(false)
    }
    .width(40)
    .height(40)
    .backgroundColor(this.theme().softBackground)
    .borderRadius(20)
    .onClick(() => {
      this.navigateTo('pages/ForumMessages');
    })
  }

  @Builder
  private PostCard(post: ForumPost) {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        this.Avatar(34)
        Column({ space: 2 }) {
          Text(this.userDisplayName(post.author))
            .fontSize(13)
            .fontColor(this.theme().textPrimary)
            .fontWeight(FontWeight.Medium)
          Text(this.formatTime(post.createdAt))
            .fontSize(11)
            .fontColor(this.theme().textSecondary)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      Text(post.title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.theme().textPrimary)
        .width('100%')

      Text(post.content)
        .fontSize(14)
        .fontColor(this.theme().textPrimary)
        .lineHeight(22)
        .width('100%')

      Row({ space: 8 }) {
        Column() {
          this.LikeAction(post)
        }
          .onClick(() => {
            this.votePost(post, 1).catch(() => {
            });
          })

        Column() {
          this.DislikeAction(post)
        }
          .onClick(() => {
            this.votePost(post, -1).catch(() => {
            });
          })

        Column() {
          this.CommentAction(post)
        }
          .onClick(() => {
            this.toggleComments(post.id).catch(() => {
            });
          })
      }
      .width('100%')

      if (this.selectedPostId === post.id) {
        Column({ space: 8 }) {
          ForEach(this.comments, (comment: ForumComment) => {
            Row({ space: 8 }) {
              this.Avatar(26)
              Column({ space: 3 }) {
                Text(this.userDisplayName(comment.author))
                  .fontSize(12)
                  .fontColor(this.theme().textSecondary)
                Text(comment.content)
                  .fontSize(13)
                  .fontColor(this.theme().textPrimary)
                  .lineHeight(20)
                  .width('100%')
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width('100%')
          }, (comment: ForumComment) => `${comment.id}`)

          Row({ space: 8 }) {
            TextInput({ text: this.newCommentContent, placeholder: '写评论' })
              .layoutWeight(1)
              .height(40)
              .fontSize(13)
              .backgroundColor(this.theme().softBackground)
              .borderRadius(12)
              .padding({ left: 12, right: 12 })
              .onChange((value: string) => {
                this.newCommentContent = value;
              })

            Text('发送')
              .fontSize(13)
              .fontColor(Color.White)
              .padding({ left: 12, right: 12, top: 10, bottom: 10 })
              .backgroundColor(this.theme().accent)
              .borderRadius(12)
              .onClick(() => {
                this.publishComment().catch(() => {
                });
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(10)
        .backgroundColor(this.theme().softBackground)
        .borderRadius(12)
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor(this.theme().cardBackground)
    .borderRadius(16)
    .border({ width: 1, color: this.theme().borderColor })
  }

  build() {
    Stack() {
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

          Text('RSS 论坛')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.theme().textPrimary)
            .layoutWeight(1)

          Text('刷新')
            .fontSize(13)
            .fontColor(this.theme().textPrimary)
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor(this.theme().softBackground)
            .borderRadius(12)
            .onClick(() => {
              this.refreshPosts().catch(() => {
              });
            })

          this.MessageButton()
          this.LogoutButton()
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 10 })

        Scroll() {
          Column({ space: 14 }) {
            Text(this.statusText)
              .fontSize(12)
              .fontColor(this.theme().textSecondary)
              .width('100%')

            Column({ space: 10 }) {
              TextInput({ text: this.newPostTitle, placeholder: '帖子标题' })
                .height(44)
                .fontSize(14)
                .backgroundColor(this.theme().softBackground)
                .borderRadius(12)
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  this.newPostTitle = value;
                })

              TextInput({ text: this.newPostContent, placeholder: '分享 RSS 阅读想法、源推荐或文章讨论' })
                .height(70)
                .fontSize(14)
                .backgroundColor(this.theme().softBackground)
                .borderRadius(12)
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  this.newPostContent = value;
                })

              Text(this.busy ? '处理中' : '发布')
                .fontSize(14)
                .fontColor(Color.White)
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 12, bottom: 12 })
                .backgroundColor(this.theme().accent)
                .borderRadius(12)
                .scale({ x: this.publishPressed ? 0.985 : 1, y: this.publishPressed ? 0.985 : 1 })
                .animation({ duration: 120, curve: Curve.EaseOut })
                .onTouch((event: TouchEvent) => {
                  this.publishPressed = event.type === TouchType.Down;
                })
                .onClick(() => {
                  this.publishPost().catch(() => {
                  });
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor(this.theme().cardBackground)
            .borderRadius(16)

            ForEach(this.posts, (post: ForumPost) => {
              this.PostCard(post)
            }, (post: ForumPost) => `${post.id}_${post.likes}_${post.dislikes}_${post.commentCount}_${post.myVote}`)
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

      if (this.profileDialogVisible) {
        Stack({ alignContent: Alignment.Center }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor('#66000000')

          Column({ space: 12 }) {
            this.Avatar(56)

            Text(this.token.length > 0 ? '设置论坛资料' : '创建论坛账号')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.theme().textPrimary)
              .width('100%')
              .textAlign(TextAlign.Center)

            TextInput({ text: this.username, placeholder: '用户名' })
              .height(44)
              .fontSize(14)
              .backgroundColor(this.theme().softBackground)
              .borderRadius(12)
              .padding({ left: 12, right: 12 })
              .onChange((value: string) => {
                this.username = value;
              })

            if (!this.token.length) {
              TextInput({ text: this.email, placeholder: '邮箱' })
                .height(44)
                .fontSize(14)
                .backgroundColor(this.theme().softBackground)
                .borderRadius(12)
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  this.email = value;
                })

              TextInput({ text: this.password, placeholder: '密码' })
                .height(44)
                .fontSize(14)
                .backgroundColor(this.theme().softBackground)
                .borderRadius(12)
                .padding({ left: 12, right: 12 })
                .onChange((value: string) => {
                  this.password = value;
                })
            }

            Text(this.statusText)
              .fontSize(12)
              .fontColor(this.theme().textSecondary)
              .lineHeight(18)
              .width('100%')

            Row({ space: 10 }) {
              if (!this.token.length) {
                Text('登录')
                  .fontSize(14)
                  .fontColor(this.theme().textPrimary)
                  .layoutWeight(1)
                  .textAlign(TextAlign.Center)
                  .padding({ top: 12, bottom: 12 })
                  .backgroundColor(this.theme().softBackground)
                  .borderRadius(12)
                  .onClick(() => {
                    this.loginForum().catch(() => {
                    });
                  })
              }

              Text(this.busy ? '处理中' : (this.token.length > 0 ? '进入论坛' : '注册并进入'))
                .fontSize(14)
                .fontColor(Color.White)
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
                .padding({ top: 12, bottom: 12 })
                .backgroundColor(this.theme().accent)
                .borderRadius(12)
                .onClick(() => {
                  this.submitProfile().catch(() => {
                  });
                })
            }
            .width('100%')
          }
          .width('84%')
          .padding(20)
          .backgroundColor(this.theme().pageBackground)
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
