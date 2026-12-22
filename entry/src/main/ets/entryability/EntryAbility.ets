import { UIAbility, Want } from '@kit.AbilityKit'
import { window } from '@kit.ArkUI'

export default class EntryAbility extends UIAbility {
  onCreate(want: Want): void {
    AppStorage.setOrCreate('gameId', want.parameters?.['game'] === 'genshin' ? 'genshin' : 'star_rail')
  }

  onNewWant(want: Want): void {
    // 从桌面重新打开时保留当前游戏，仅快捷方式指定游戏时切换。
    const game = want.parameters?.['game']
    if (game === 'genshin' || game === 'star_rail') {
      AppStorage.setOrCreate('gameId', game)
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Game', (err) => {
      if (err.code) {
        console.error('加载游戏页面失败', err)
      }
    })
  }
}
