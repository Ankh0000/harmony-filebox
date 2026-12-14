import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

/**
 * 卡片通过 FormLink 路由回来时，应用可能已经在后台，所以 onCreate 和 onNewWant 都要处理。
 * 参数统一写进 AppStorage，页面用请求序号触发，避免同一路径重复触发时被忽略。
 */
const DOMAIN = 0x0000;
const TAG = 'FileBox';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.publish(want);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.publish(want);
  }

  onWindowStageCreate(stage: window.WindowStage): void {
    stage.loadContent('pages/Index', (error) => {
      if (error.code) {
        hilog.error(DOMAIN, TAG, '加载文件库页面失败，错误码 %{public}d', error.code);
        return;
      }

      stage.getMainWindow().then((mainWindow: window.Window) => {
        mainWindow.setWindowSystemBarProperties({
          statusBarColor: '#111820',
          statusBarContentColor: '#F3F6F7',
          navigationBarColor: '#111820',
          navigationBarContentColor: '#F3F6F7'
        }).catch(() => {
          hilog.warn(DOMAIN, TAG, '系统使用默认状态栏颜色');
        });
      }).catch(() => {
        hilog.warn(DOMAIN, TAG, '系统使用默认状态栏颜色');
      });
    });
  }

  private publish(want: Want): void {
    const parameters = want.parameters;
    if (!parameters) {
      return;
    }
    const tab = parameters['tab'];
    const openPath = parameters['openPath'];
    const focusSearch = parameters['focusSearch'];
    // 卡片路由的参数名一旦对不上，页面就收不到请求；把实际收到的键打出来，省得靠猜。
    hilog.info(DOMAIN, TAG, '路由参数 tab=%{public}s openPath=%{public}s focusSearch=%{public}s',
      String(tab), String(openPath), String(focusSearch));

    if (typeof tab === 'string' && tab.length > 0) {
      AppStorage.setOrCreate('fileboxTab', tab);
    }
    if (typeof openPath === 'string' && openPath.length > 0) {
      AppStorage.setOrCreate('fileboxOpenPath', openPath);
    }
    AppStorage.setOrCreate('fileboxFocusSearch', focusSearch === true || focusSearch === 'true');

    const previous = AppStorage.get<number>('fileboxRequest') ?? 0;
    AppStorage.setOrCreate('fileboxRequest', previous + 1);
  }
}
