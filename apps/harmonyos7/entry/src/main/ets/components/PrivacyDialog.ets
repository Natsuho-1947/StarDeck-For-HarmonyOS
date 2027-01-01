import { common, Want } from '@kit.AbilityKit';

@Component
export struct PrivacyModalView {
  @Prop firstLaunch: boolean = true;
  @Prop appVersion: string = '0.3.0';
  @State linkHint: string = '点击使用系统浏览器打开（也可长按复制）';
  onAccept: () => void = () => {};
  onDecline: () => void = () => {};
  onClose: () => void = () => {};

  private readonly privacyUrl: string =
    'https://docs.qq.com/doc/DRGdkb2pjV3NVUHBB';
  private readonly bridgeReleaseUrl: string =
    'https://github.com/Natsuho-1947/StarDeck-For-HarmonyOS/releases/latest';

  private openExternalUrl(uri: string, okMsg: string, failMsg: string): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const want: Want = {
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: uri
      };
      ctx.startAbility(want).then(() => {
        this.linkHint = okMsg;
      }).catch(() => {
        this.linkHint = failMsg;
      });
    } catch (_err) {
      this.linkHint = failMsg;
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // Dim modal backdrop
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('rgba(2, 5, 9, 0.84)')
        .onClick(() => {
          if (!this.firstLaunch) {
            this.onClose();
          }
        })

      // Dialog panel (Dark HUD styling, adaptive for tablet & 2in1)
      Column({ space: 0 }) {
        // Header bar
        Row({ space: 8 }) {
          Row().width(4).height(14).backgroundColor('#2DC4E4')
          Text(this.firstLaunch ? '隐私政策与免责声明' : `关于 CitizenMFD · v${this.appVersion}`)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor('#E6FAFF')
          Blank()
          Text(`v${this.appVersion}`)
            .fontSize(10.5)
            .fontWeight(FontWeight.Bold)
            .fontColor('#2DC4E4')
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor('#0B2230')
            .border({ width: 1, color: '#24526B' })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .backgroundColor('#0A1A26')
        .border({ width: { bottom: 1 }, color: '#1B4358' })

        // Scrollable legal body
        Scroll() {
          Column({ space: 10 }) {
            Text('欢迎使用 CitizenMFD。在开始使用前，请仔细阅读以下隐私政策与免责声明：')
              .fontSize(12.5)
              .fontColor('#B8DCE8')
              .lineHeight(19)
              .width('100%')

            Column({ space: 4 }) {
              Text('1. 隐私保护（零数据收集）')
                .fontSize(12.5)
                .fontWeight(FontWeight.Bold)
                .fontColor('#2DC4E4')
              Text('本应用不设账号体系、不接入任何第三方统计或广告 SDK，不会收集、上传或共享您的任何个人信息、设备标识或游戏账号凭证。')
                .fontSize(12)
                .fontColor('#C6E0EA')
                .lineHeight(18)
              Text('所有遥测与指令仅通过您主动输入的局域网地址（如 ws://192.168.x.x:29430/ws）在您自有设备间直连传输。本地仅保存您填写的连接地址与本同意标记（可随时在系统设置中清除应用数据删除）。')
                .fontSize(12)
                .fontColor('#C6E0EA')
                .lineHeight(18)
            }
            .width('100%')
            .padding(10)
            .backgroundColor('#03080D')
            .border({ width: { left: 2.5, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })
            .alignItems(HorizontalAlign.Start)

            Column({ space: 4 }) {
              Text('2. 权限说明（仅两项基础权限）')
                .fontSize(12.5)
                .fontWeight(FontWeight.Bold)
                .fontColor('#33C784')
              Text('• INTERNET（网络访问）：仅用于连接您在本地局域网运行的 PC Bridge WebSocket 服务。')
                .fontSize(12)
                .fontColor('#C6E0EA')
                .lineHeight(18)
              Text('• VIBRATE（触感反馈）：仅用于按键点击与限速滚轮操作时的短促震动提示。')
                .fontSize(12)
                .fontColor('#C6E0EA')
                .lineHeight(18)
              Text('在您点击“同意并继续”之前，本应用不会发起任何网络连接或调用震动硬件。')
                .fontSize(11.5)
                .fontColor('#8CB6C7')
                .lineHeight(17)
            }
            .width('100%')
            .padding(10)
            .backgroundColor('#03080D')
            .border({ width: { left: 2.5, top: 1, right: 1, bottom: 1 }, color: '#1B4358' })
            .alignItems(HorizontalAlign.Start)

            Column({ space: 4 }) {
              Text('3. 非官方社区项目免责声明')
                .fontSize(12.5)
                .fontWeight(FontWeight.Bold)
                .fontColor('#E89A2C')
              Text('本项目为非官方开源社区工具，与任何游戏厂商、硬件品牌或平台方均无隶属、授权或赞助关系。')
                .fontSize(12)
                .fontColor('#C6E0EA')
                .lineHeight(18)
              Text('配套本地桥接服务仅通过受支持应用的官方本地遥测接口（默认 127.0.0.1:2942）读取当前会话数据并触发官方允许的快捷指令，不读取程序内存、不修改目标文件、不绕过任何安全机制。')
                .fontSize(12)
                .fontColor('#C6E0EA')
                .lineHeight(18)
            }
            .width('100%')
            .padding(10)
            .backgroundColor('#03080D')
            .border({ width: { left: 2.5, top: 1, right: 1, bottom: 1 }, color: '#5C4012' })
            .alignItems(HorizontalAlign.Start)

            Column({ space: 4 }) {
              Text('在线隐私政策与免责声明：')
                .fontSize(11)
                .fontColor('#7CA4B8')
              Text(this.privacyUrl)
                .fontSize(10.5)
                .fontColor('#2DC4E4')
                .decoration({ type: TextDecorationType.Underline, color: '#2DC4E4' })
                .copyOption(CopyOptions.LocalDevice)
                .onClick(() => {
                  this.openExternalUrl(
                    this.privacyUrl,
                    '已在系统浏览器中打开在线隐私政策',
                    '未能拉起系统浏览器，请长按上方链接复制访问'
                  );
                })
              if (!this.firstLaunch) {
                Text('PC 桥接端下载（Windows 免安装版 · GitHub Releases）：')
                  .fontSize(11)
                  .fontColor('#7CA4B8')
                  .margin({ top: 8 })
                Text(this.bridgeReleaseUrl)
                  .fontSize(10.5)
                  .fontColor('#33C784')
                  .decoration({ type: TextDecorationType.Underline, color: '#33C784' })
                  .copyOption(CopyOptions.LocalDevice)
                  .onClick(() => {
                    this.openExternalUrl(
                      this.bridgeReleaseUrl,
                      '已在系统浏览器中打开 PC 桥接端下载页',
                      '未能拉起系统浏览器，请长按上方链接复制访问'
                    );
                  })
              }
              Text(this.linkHint)
                .fontSize(10)
                .fontColor('#6C95A8')
                .margin({ top: 4 })
            }
            .width('100%')
            .padding({ top: 2, bottom: 2 })
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(16)
        }
        .constraintSize({ maxHeight: 420 })
        .width('100%')

        // Footer action buttons
        if (this.firstLaunch) {
          Row({ space: 10 }) {
            Button('不同意并退出')
              .layoutWeight(1)
              .height(42)
              .fontSize(13.5)
              .fontWeight(FontWeight.Bold)
              .borderRadius(0)
              .fontColor('#FFC5C5')
              .backgroundColor('#2B1216')
              .border({ width: 1, color: '#DF3E47' })
              .onClick(() => {
                this.onDecline();
              })

            Button('同意并继续')
              .layoutWeight(1.2)
              .height(42)
              .fontSize(13.5)
              .fontWeight(FontWeight.Bold)
              .borderRadius(0)
              .fontColor('#031016')
              .backgroundColor('#2DC4E4')
              .border({ width: 1, color: '#7CE5F7' })
              .onClick(() => {
                this.onAccept();
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 14 })
          .backgroundColor('#08141E')
          .border({ width: { top: 1 }, color: '#1B4358' })
        } else {
          Row() {
            Button('关闭')
              .width('100%')
              .height(40)
              .fontSize(13.5)
              .fontWeight(FontWeight.Bold)
              .borderRadius(0)
              .fontColor('#E6FAFF')
              .backgroundColor('#103447')
              .border({ width: 1, color: '#2DC4E4' })
              .onClick(() => {
                this.onClose();
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 14 })
          .backgroundColor('#08141E')
          .border({ width: { top: 1 }, color: '#1B4358' })
        }
      }
      .width('88%')
      .constraintSize({ maxWidth: 620 })
      .backgroundColor('#060D15')
      .border({ width: 1.5, color: '#2DC4E4' })
    }
    .width('100%')
    .height('100%')
  }
}
