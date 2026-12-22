import { webview } from '@kit.ArkWeb'
import { url } from '@kit.ArkTS'
import { window } from '@kit.ArkUI'
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit'
import { common } from '@kit.AbilityKit'
import { MobileUserAgent, PCUserAgent } from '../common'
import { idleKeepAlive } from '../common/idleKeepAlive'
import { GameAudioTask } from '../common/GameAudioTask'
import { gameUrl } from '../model/model'

const IS_PC = deviceInfo.deviceType === '2in1'
const IS_MOBILE = deviceInfo.deviceType === 'phone' || deviceInfo.deviceType === 'tablet'
const USER_AGENT = IS_PC ? PCUserAgent : MobileUserAgent

interface Popup {
  id: number
  controller: webview.WebviewController
}

@Entry
@Component
struct GamePage {
  @StorageProp('gameId') @Watch('switchGame') gameId: string = 'star_rail'
  @State private hasError: boolean = false
  @State private popups: Popup[] = []
  private nextPopupId: number = 0

  private controller: webview.WebviewController = new webview.WebviewController()
  private context: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext
  private audioTask: GameAudioTask = new GameAudioTask(this.context)
  private activationTimer: number = -1
  private orientationPending: Promise<void> = Promise.resolve()

  private handleVisibility = (visible: boolean): void => {
    clearTimeout(this.activationTimer)
    if (visible) {
      return
    }
    // 等 ArkWeb 处理隐藏事件后仅激活一次，不轮询或刷新游戏。
    this.activationTimer = setTimeout(() => {
      if (this.hasError) {
        return
      }
      try {
        this.controller.onActive()
      } catch (e) {
        console.error('后台激活 ArkWeb 失败', e)
      }
    }, 100)
  }

  private setOrientation(orientation: window.Orientation): void {
    // 快速开关子窗口时，等上一次旋转完成后再设置方向。
    this.orientationPending = this.orientationPending.then(() => {
      return this.context.windowStage.getMainWindowSync().setPreferredOrientation(orientation)
    }).catch((e: BusinessError) => console.error('设置窗口方向失败', e))
  }

  private setPopups(popups: Popup[]): void {
    const hadPopup = this.popups.length > 0
    this.popups = popups
    const hasPopup = popups.length > 0
    if (hadPopup === hasPopup || !IS_MOBILE) {
      return
    }
    this.setOrientation(hasPopup ? window.Orientation.AUTO_ROTATION : window.Orientation.LANDSCAPE)
  }

  private openPopup = (event: OnWindowNewEvent): void => {
    const controller = new webview.WebviewController()
    this.setPopups(this.popups.concat({ id: this.nextPopupId++, controller }))
    event.handler.setWebController(controller)
  }

  private closePopup(id: number): void {
    this.setPopups(this.popups.filter(popup => popup.id !== id))
  }

  onBackPress(): boolean {
    const popup = this.popups[this.popups.length - 1]
    if (!popup) {
      return true
    }
    try {
      if (popup.controller.accessBackward()) {
        popup.controller.backward()
        return true
      }
    } catch (e) {
      console.error('子窗口后退失败', e)
    }
    this.closePopup(popup.id)
    return true
  }

  private switchGame(): void {
    this.setPopups([])
    this.audioTask.stop()
    clearTimeout(this.activationTimer)
    // 新页面使用独立控制器，避免切换时与旧 Web 实例同时绑定。
    this.controller = new webview.WebviewController()
    this.hasError = false
  }

  aboutToDisappear() {
    this.audioTask.dispose()
    clearTimeout(this.activationTimer)

    try {
      const current = this.context.windowStage.getMainWindowSync()
      if (IS_PC) {
        current.setWindowDecorVisible(true)
        current.recover().catch((e: BusinessError) => console.error('recover failed', e))
      } else if (IS_MOBILE) {
        current.off('windowVisibilityChange', this.handleVisibility)
        current.disableLandscapeMultiWindow()
          .catch((e: BusinessError) => console.error('disableLandscapeMultiWindow failed', e))
        this.setOrientation(window.Orientation.PORTRAIT)
      }
    } catch (e) {
      console.error('恢复游戏窗口失败', e)
    }
  }

  aboutToAppear() {
    this.audioTask.listen()

    try {
      const current = this.context.windowStage.getMainWindowSync()
      current.setWindowSystemBarEnable([])
      current.setWindowLayoutFullScreen(true)

      if (IS_PC) {
        current.setWindowDecorVisible(false)
        current.maximize(window.MaximizePresentation.ENTER_IMMERSIVE_DISABLE_TITLE_AND_DOCK_HOVER)
          .catch((e: BusinessError) => console.error('maximize failed', e))
      } else if (IS_MOBILE) {
        this.setOrientation(window.Orientation.LANDSCAPE)
        current.enableLandscapeMultiWindow()
          .catch((e: BusinessError) => console.error('enableLandscapeMultiWindow failed', e))
        current.on('windowVisibilityChange', this.handleVisibility)
      }
    } catch (e) {
      console.error('配置游戏窗口失败', e)
    }
  }

  private loadFailed(controller: webview.WebviewController, request: WebResourceRequest): void {
    if (controller === this.controller && request.isMainFrame()) {
      this.hasError = true
      this.audioTask.stop()
    }
  }

  @Builder
  gameWeb(gameId: string, controller: webview.WebviewController) {
    Web({ src: gameUrl(gameId), controller })
      .onControllerAttached(() => controller.setCustomUserAgent(USER_AGENT))
      .fileAccess(true)
      .javaScriptAccess(true)
      .domStorageAccess(true)
      .databaseAccess(true)
      .mixedMode(MixedMode.All)
      .onlineImageAccess(true)
      .zoomAccess(true)
      .pinchSmooth(true)
      .multiWindowAccess(true)
      .onWindowNew(this.openPopup)
      .runJavaScriptOnDocumentEnd([idleKeepAlive])
      .onAudioStateChanged(event => {
        if (controller === this.controller && !this.hasError) {
          this.audioTask.playbackChanged(event.playing, gameId)
        }
      })
      .onErrorReceive(event => this.loadFailed(controller, event.request))
      .onHttpErrorReceive(event => this.loadFailed(controller, event.request))
      .width('100%')
      .height('100%')
  }

  build() {
    Stack() {
      if (this.hasError) {
        Column() {
          Text('加载失败')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .margin({ bottom: 10 })
          Text('页面加载失败，请检查网络连接')
            .fontSize(14)
            .textAlign(TextAlign.Center)
            .margin({ bottom: 20 })
          Button('重试')
            .onClick(() => this.switchGame())
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(0xF5F5F5)
        .padding(20)
      } else {
        // 仅切换游戏时重建主 WebView，子窗口变化不影响游戏会话。
        ForEach([this.gameId], (id: string) => {
          this.gameWeb(id, this.controller)
        }, (id: string) => id)
      }
      ForEach(this.popups, (popup: Popup) => {
        PopupPage({
          controller: popup.controller,
          openPopup: this.openPopup,
          closePopup: () => this.closePopup(popup.id)
        })
      }, (popup: Popup) => popup.id.toString())
    }
    .width('100%')
    .height('100%')
  }
}

@Component
struct PopupPage {
  controller?: webview.WebviewController
  openPopup: (event: OnWindowNewEvent) => void = () => {}
  closePopup: () => void = () => {}
  @State private origin: string = ''

  build() {
    Column() {
      Text(this.origin).fontSize(12).maxLines(1).padding(4)
      Web({ src: '', controller: this.controller! })
        .onControllerAttached(() => this.controller?.setCustomUserAgent(USER_AGENT))
        .domStorageAccess(true)
        .fileAccess(false)
        .multiWindowAccess(true)
        .onWindowNew(this.openPopup)
        .onWindowExit(this.closePopup)
        .onPageBegin(event => {
          this.origin = /^https?:\/\//.test(event.url) ? url.URL.parseURL(event.url).origin : ''
        })
        .layoutWeight(1)
        .width('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.White)
  }
}
