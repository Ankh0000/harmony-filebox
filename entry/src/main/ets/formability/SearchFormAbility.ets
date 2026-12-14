import { Want } from '@kit.AbilityKit';
import { FormExtensionAbility, formBindingData, formProvider } from '@kit.FormKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { StorageAnalyzer, StorageReport } from '../model/StorageAnalyzer';
import { RecentStore, sceneOf } from '../model/RecentStore';
import { STAGING_PREFIX } from '../model/FileLibrary';
import { formatSize } from '../view/Theme';

/**
 * 桌面卡片的数据提供方。
 * onAddForm 必须同步返回，所以先给一份只依赖本地记录的快照，存储统计随后异步补齐并回推，
 * 这样卡片创建时不阻塞，桌面也不会出现空白帧。
 */

interface CardData {
  scene: string;
  clock: string;
  total: string;
  count: string;
  reclaim: string;
  suggestionTitle: string;
  suggestionName: string;
  suggestionPath: string;
  recentNames: string[];
  recentCategories: string[];
  recentPaths: string[];
}

const TAG = 'FileBoxForm';
const DOMAIN = 0x0000;
const RECENT_LIMIT = 3;

export default class SearchFormAbility extends FormExtensionAbility {
  private readonly recents: RecentStore = new RecentStore();

  onAddForm(want: Want): formBindingData.FormBindingData {
    this.recents.initialize(this.context);
    const formId = this.formIdOf(want);
    const data = this.snapshot();
    if (formId.length > 0) {
      this.refresh(formId, data);
    }
    return formBindingData.createFormBindingData(data);
  }

  onUpdateForm(formId: string): void {
    this.recents.initialize(this.context);
    this.refresh(formId, this.snapshot());
  }

  onFormEvent(formId: string, message: string): void {
    if (message !== 'refresh') {
      return;
    }
    this.recents.initialize(this.context);
    this.refresh(formId, this.snapshot());
  }

  private formIdOf(want: Want): string {
    const parameters = want.parameters;
    if (!parameters) {
      return '';
    }
    const identity = parameters['ohos.extra.param.key.form_identity'];
    return typeof identity === 'string' ? identity : '';
  }

  /** 只读本地记录，不碰文件系统，可以同步返回。 */
  private snapshot(): CardData {
    const now = new Date();
    const scene = sceneOf(now.getHours());
    const items = this.recents.list();
    const suggestions = this.recents.suggest(now.getHours());
    const primary = suggestions.length > 0 ? suggestions[0] : undefined;

    const names: string[] = [];
    const categories: string[] = [];
    const paths: string[] = [];
    for (let index = 0; index < Math.min(RECENT_LIMIT, items.length); index++) {
      names.push(items[index].name);
      categories.push(items[index].category);
      paths.push(items[index].path);
    }

    return {
      scene: scene.label,
      clock: now.getHours().toString().padStart(2, '0') + ':' + now.getMinutes().toString().padStart(2, '0'),
      total: '统计中',
      count: '—',
      reclaim: '—',
      suggestionTitle: primary ? primary.title : '',
      suggestionName: primary ? primary.name : '',
      suggestionPath: primary ? primary.path : '',
      recentNames: names,
      recentCategories: categories,
      recentPaths: paths
    };
  }

  private refresh(formId: string, base: CardData): void {
    const root = this.context.filesDir + '/library';
    const analyzer = new StorageAnalyzer([root], STAGING_PREFIX);
    analyzer.scan().then((report: StorageReport) => {
      const data: CardData = {
        scene: base.scene,
        clock: base.clock,
        total: formatSize(report.totalSize),
        count: report.fileCount.toString() + ' 个文件',
        reclaim: report.reclaimable.length > 0 ?
          '可回收 ' + formatSize(report.reclaimableSize) : '无需清理',
        suggestionTitle: base.suggestionTitle,
        suggestionName: base.suggestionName,
        suggestionPath: base.suggestionPath,
        recentNames: base.recentNames,
        recentCategories: base.recentCategories,
        recentPaths: base.recentPaths
      };
      return formProvider.updateForm(formId, formBindingData.createFormBindingData(data));
    }).catch((error: BusinessError) => {
      hilog.warn(DOMAIN, TAG, '卡片刷新失败，错误码 %{public}d', error.code);
    });
  }
}
