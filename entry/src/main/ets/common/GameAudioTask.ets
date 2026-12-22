import { common, wantAgent } from '@kit.AbilityKit'
import { backgroundTaskManager } from '@kit.BackgroundTasksKit'
import { BusinessError } from '@kit.BasicServicesKit'

export class GameAudioTask {
  private context: common.UIAbilityContext
  private task?: backgroundTaskManager.ContinuousTaskNotification
  private stopTimer: number = -1
  private pending: Promise<void> = Promise.resolve()

  constructor(context: common.UIAbilityContext) {
    this.context = context
  }

  private onCancel = (info: backgroundTaskManager.ContinuousTaskCancelInfo): void => {
    // 与任务启停串行，忽略上一局的延迟通知。
    this.pending = this.pending.then(() => {
      const id = this.task?.continuousTaskId
      if (id === undefined || id === info.id) {
        this.task = undefined
      }
    })
  }

  listen(): void {
    try {
      backgroundTaskManager.on('continuousTaskCancel', this.onCancel)
    } catch (e) {
      console.error('监听音频任务取消失败', e)
    }
  }

  dispose(): void {
    this.stop()
    try {
      backgroundTaskManager.off('continuousTaskCancel', this.onCancel)
    } catch (e) {
      console.error('移除音频任务监听失败', e)
    }
  }

  playbackChanged(playing: boolean, gameId: string): void {
    clearTimeout(this.stopTimer)
    if (playing) {
      this.update(gameId)
    } else {
      // 窗口隐藏和重新激活 ArkWeb 之间可能短暂停音。
      this.stopTimer = setTimeout(() => this.update(), 5000)
    }
  }

  stop(): void {
    clearTimeout(this.stopTimer)
    this.update()
  }

  private update(gameId?: string): void {
    // 串行处理，避免切换游戏时上一次申请晚于停止请求完成。
    this.pending = this.pending.then(async () => {
      if (gameId && !this.task) {
        const ability = this.context.abilityInfo
        const agent = await wantAgent.getWantAgent({
          wants: [{ bundleName: ability.bundleName, abilityName: ability.name, parameters: { game: gameId } }],
          actionType: wantAgent.OperationType.START_ABILITY,
          requestCode: 0,
          wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
        })
        this.task = await backgroundTaskManager.startBackgroundRunning(this.context, ['audioPlayback'], agent)
      } else if (!gameId && this.task) {
        await backgroundTaskManager.stopBackgroundRunning(this.context)
        this.task = undefined
      }
    }).catch((e: BusinessError) => console.error('游戏音频长时任务失败', e.code, e.message))
  }
}
