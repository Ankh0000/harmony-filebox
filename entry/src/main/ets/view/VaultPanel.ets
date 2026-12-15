import { Vault, VaultError, VaultItem, describeError } from '../model/Vault';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { promptAction } from '@kit.ArkUI';
import { apiLevel } from '../common/Compat';
import {
  ACCENT,
  BACKGROUND,
  CONTROL,
  DANGER,
  FOREGROUND,
  SECONDARY,
  SURFACE,
  WARNING,
  formatSize,
  formatTime
} from './Theme';
import { FileIcon } from './FileIcon';

/**
 * 加密空间面板。密钥只在 Vault 实例里以内存形式持有，面板不保存密码明文；
 * 锁定后列表立即清空，重新进入必须再次验证密码。
 */
@Component
export struct VaultPanel {
  @Prop @Watch('reload') revision: number = 0;
  @Prop restoreDirectory: string = '';
  @State private configured: boolean = false;
  @State private unlocked: boolean = false;
  @State private items: VaultItem[] = [];
  @State private password: string = '';
  @State private confirmPassword: string = '';
  @State private changing: boolean = false;
  @State private currentPassword: string = '';
  @State private nextPassword: string = '';
  @State private busy: boolean = false;
  @State private status: string = '';
  vault: Vault | undefined = undefined;
  /** 还原会往文件库写回明文，文件页与存储页都要跟着刷新，所以由外部注入回调而不是面板自己悄悄改。 */
  onRestored: () => void = () => {
  };

  aboutToAppear(): void {
    this.reload();
  }

  reload(): void {
    const vault = this.vault;
    if (!vault) {
      return;
    }
    vault.isConfigured().then((configured: boolean) => {
      this.configured = configured;
      this.unlocked = vault.isUnlocked();
      this.items = this.unlocked ? vault.list() : [];
    }).catch(() => {
      this.status = '加密空间不可用。';
    });
  }

  private async run(action: () => Promise<string>, pending: string = ''): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.status = pending;
    try {
      const message = await action();
      if (message) {
        this.status = message;
      }
    } catch (error) {
      // 界面上只给一句通用提示，真实原因（例如加密框架参数不合法）必须留痕，否则无从排查。
      hilog.error(0x0001, 'FileBoxVault', '加密操作失败: %{public}s', describeError(error));
      this.status = error instanceof VaultError ? error.message : '加密操作失败，请重试。';
    } finally {
      this.busy = false;
      this.password = '';
      this.confirmPassword = '';
      this.currentPassword = '';
      this.nextPassword = '';
      this.reload();
    }
  }

  private setup(): void {
    const vault = this.vault;
    if (!vault) {
      return;
    }
    const password = this.password;
    const confirm = this.confirmPassword;
    if (password !== confirm) {
      this.status = '两次输入的密码不一致。';
      return;
    }
    this.run(async (): Promise<string> => {
      await vault.setup(password);
      return '加密空间已启用';
    }, '正在派生密钥…');
  }

  private unlock(): void {
    const vault = this.vault;
    if (!vault) {
      return;
    }
    const password = this.password;
    this.run(async (): Promise<string> => {
      await vault.unlock(password);
      return '已解锁';
    }, '正在派生密钥…');
  }

  private lock(): void {
    this.vault?.lock();
    this.items = [];
    this.unlocked = false;
    this.status = '已锁定';
  }

  private restore(item: VaultItem): void {
    const vault = this.vault;
    if (!vault || !this.restoreDirectory) {
      return;
    }
    this.run(async (): Promise<string> => {
      await vault.restore(item.id, this.restoreDirectory);
      this.onRestored();
      return '已还原到文件库';
    });
  }

  private async confirmRemove(item: VaultItem): Promise<void> {
    const vault = this.vault;
    if (!vault || this.busy) {
      return;
    }
    const options: promptAction.ShowDialogOptions = {
      title: '从加密空间删除',
      message: '删除「' + item.name + '」？密文删除后无法恢复。',
      buttons: [
        { text: '取消', color: '#49616F' },
        { text: '删除', color: DANGER }
      ]
    };
    // getUIContext() 从 API 11 才有，低版本用全局 promptAction（API 9 起）。
    const result = await (apiLevel() >= 11 ?
      this.getUIContext().getPromptAction().showDialog(options) :
      promptAction.showDialog(options));
    if (result.index !== 1) {
      return;
    }
    this.run(async (): Promise<string> => {
      await vault.remove(item.id);
      return '已删除';
    });
  }

  private changePassword(): void {
    const vault = this.vault;
    if (!vault) {
      return;
    }
    const current = this.currentPassword;
    const next = this.nextPassword;
    this.run(async (): Promise<string> => {
      await vault.changePassword(current, next);
      this.changing = false;
      return '密码已更新';
    });
  }

  // @Builder 按值传参时，状态变量变化不会刷新 Builder 内部的 UI。
  // 密码框的文本必须跟着状态走（操作结束后要清空），所以直接读状态变量而不是把文本当参数传进来。
  @Builder
  private passwordInput() {
    TextInput({ text: this.password, placeholder: this.configured ? '输入密码' : '设置密码' })
      .type(InputType.Password)
      .fontColor(FOREGROUND)
      .placeholderColor(SECONDARY)
      .height(44)
      .width('100%')
      .backgroundColor(BACKGROUND)
      .onChange((value: string) => {
        this.password = value;
      })
  }

  @Builder
  private confirmInput(placeholder: string) {
    TextInput({ text: this.confirmPassword, placeholder: placeholder })
      .type(InputType.Password)
      .fontColor(FOREGROUND)
      .placeholderColor(SECONDARY)
      .height(44)
      .width('100%')
      .backgroundColor(BACKGROUND)
      .onChange((value: string) => {
        this.confirmPassword = value;
      })
  }

  @Builder
  private currentPasswordInput() {
    TextInput({ text: this.currentPassword, placeholder: '当前密码' })
      .type(InputType.Password)
      .fontColor(FOREGROUND)
      .placeholderColor(SECONDARY)
      .height(44)
      .width('100%')
      .backgroundColor(BACKGROUND)
      .onChange((value: string) => {
        this.currentPassword = value;
      })
  }

  @Builder
  private nextPasswordInput() {
    TextInput({ text: this.nextPassword, placeholder: '新密码' })
      .type(InputType.Password)
      .fontColor(FOREGROUND)
      .placeholderColor(SECONDARY)
      .height(44)
      .width('100%')
      .backgroundColor(BACKGROUND)
      .onChange((value: string) => {
        this.nextPassword = value;
      })
  }

  @Builder
  private lockedView() {
    Column({ space: 12 }) {
      Column({ space: 4 }) {
        Text(this.configured ? '解锁加密空间' : '设置加密空间密码')
          .fontSize(17).fontWeight(FontWeight.Medium).fontColor(FOREGROUND)
        Text(this.configured ? '文件以 AES-256-GCM 加密存放，密钥由密码派生，不落盘。' :
          '密码至少 6 位。请务必记住，忘记后文件无法恢复。')
          .fontSize(12).fontColor(SECONDARY)
      }.alignItems(HorizontalAlign.Start).width('100%')

      this.passwordInput()
      if (!this.configured) {
        this.confirmInput('再次输入密码')
      }

      Button(this.configured ? '解锁' : '启用加密空间')
        .fontColor(BACKGROUND)
        .backgroundColor(ACCENT)
        .width('100%')
        .height(44)
        .enabled(!this.busy && this.password.length > 0)
        .onClick(() => {
          if (this.configured) {
            this.unlock();
          } else {
            this.setup();
          }
        })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(SURFACE)
    .borderRadius(10)
  }

  @Builder
  private itemRow(item: VaultItem) {
    Row({ space: 10 }) {
      Row() {
        FileIcon({ iconKey: item.category, iconSize: 18, tint: ACCENT })
      }.width(44).height(40).justifyContent(FlexAlign.Center)
        .backgroundColor(CONTROL).borderRadius(7)

      Column({ space: 4 }) {
        Text(item.name).fontSize(15).fontColor(FOREGROUND).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        Text(item.category + ' · ' + formatSize(item.size) + ' · ' + formatTime(item.addedAt))
          .fontSize(12).fontColor(SECONDARY).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)

      Button('操作')
        .fontSize(13).fontColor(FOREGROUND).backgroundColor(CONTROL).borderRadius(7).height(36)
        .enabled(!this.busy)
        .bindMenu([
          { value: '还原到文件库', action: () => this.restore(item) },
          { value: '删除', action: () => { this.confirmRemove(item); } }
        ])
    }
    .width('100%')
    .padding(12)
    .backgroundColor(SURFACE)
    .borderRadius(9)
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text('加密空间').fontSize(18).fontWeight(FontWeight.Medium).fontColor(FOREGROUND).layoutWeight(1)
        if (this.unlocked) {
          Button('锁定')
            .fontSize(13).fontColor(FOREGROUND).backgroundColor(CONTROL).height(36)
            .onClick(() => this.lock())
        }
      }.width('100%')

      if (this.status) {
        Text(this.status).fontSize(13).fontColor(ACCENT).width('100%')
      }

      if (!this.unlocked) {
        this.lockedView()
        Blank().layoutWeight(1)
      } else {
        if (this.changing) {
          Column({ space: 10 }) {
            Text('修改密码').fontSize(15).fontWeight(FontWeight.Medium).fontColor(FOREGROUND)
            Text('修改后所有密文会用新密钥重新封装。').fontSize(12).fontColor(SECONDARY)
            this.currentPasswordInput()
            this.nextPasswordInput()
            Row({ space: 8 }) {
              Button('确认修改').fontColor(BACKGROUND).backgroundColor(ACCENT).height(40).layoutWeight(1)
                .enabled(!this.busy && this.currentPassword.length > 0 && this.nextPassword.length > 0)
                .onClick(() => this.changePassword())
              Button('取消').fontColor(FOREGROUND).backgroundColor(CONTROL).height(40).layoutWeight(1)
                .onClick(() => {
                  this.changing = false;
                })
            }.width('100%')
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
          .padding(14)
          .backgroundColor(SURFACE)
          .borderRadius(10)
        }

        Row({ space: 8 }) {
          Text('已加密 ' + this.items.length.toString() + ' 个文件')
            .fontSize(13).fontColor(SECONDARY).layoutWeight(1)
          Button('修改密码')
            .fontSize(13).fontColor(FOREGROUND).backgroundColor(CONTROL).height(34)
            .enabled(!this.busy)
            .onClick(() => {
              this.changing = true;
            })
        }.width('100%')

        if (this.items.length === 0) {
          Column({ space: 8 }) {
            Text('加密空间是空的').fontSize(16).fontColor(FOREGROUND)
            Text('在文件列表的「操作」菜单里选择「加密到保险箱」即可移入。')
              .fontSize(13).fontColor(SECONDARY).textAlign(TextAlign.Center)
          }
          .justifyContent(FlexAlign.Center)
          .width('100%')
          .layoutWeight(1)
          .backgroundColor(SURFACE)
          .borderRadius(10)
        } else {
          List({ space: 7 }) {
            ForEach(this.items, (item: VaultItem) => {
              ListItem() {
                this.itemRow(item)
              }
            }, (item: VaultItem) => item.id)
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
        }
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .height('100%')
  }
}
