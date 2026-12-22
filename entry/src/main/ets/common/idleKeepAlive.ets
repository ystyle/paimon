import { GENSHIN_ORIGIN, STAR_RAIL_ORIGIN } from '../model/model'

// 通知栏也会显示充值、网络等消息，只确认无操作倒计时。
export const idleKeepAlive: ScriptItem = {
  scriptRules: [STAR_RAIL_ORIGIN, GENSHIN_ORIGIN],
  script: `(() => {
    if (window !== window.top) return;
    let confirmed = null;
    const check = () => {
      const message = document?.querySelector('.game-noti__container .game-noti__msg');
      const text = message?.textContent.replace(/\\s/g, '') || '';
      if (!/^由于您长时间未操作，将在\\d+(?:s|秒)后退出游戏，进行任意操作可继续游戏[。！]?$/.test(text)) {
        confirmed = null;
        return;
      }
      const button = message.closest('.game-noti__container').querySelector('.game-noti__button');
      if (!button || button === confirmed || button.textContent.trim() !== '我知道了') return;
      confirmed = button;
      button.click();
    };
    new MutationObserver(check).observe(document, { childList: true, characterData: true, subtree: true });
    check();
  })();`
}
