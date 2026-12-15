import { common, Want, wantConstant } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import { fileIo, picker } from '@kit.CoreFileKit';
import { apiLevel } from '../common/Compat';
import {
  ALL_FILES,
  FILE_CATEGORIES,
  DeviceDirectory,
  FileLibrary,
  LibraryEntry,
  LibraryError,
  STAGING_PREFIX,
  classify
} from '../model/FileLibrary';
import { FileDataSource } from '../model/FileDataSource';
import { ThumbnailCache } from '../model/ThumbnailCache';
import { RecentStore } from '../model/RecentStore';
import { Vault, VaultError } from '../model/Vault';
import { StoragePanel } from '../view/StoragePanel';
import { VaultPanel } from '../view/VaultPanel';
import { SuggestPanel } from '../view/SuggestPanel';
import { ThumbnailView } from '../view/ThumbnailView';
import {
  ACCENT,
  BACKGROUND,
  BORDER,
  CONTROL,
  DANGER,
  FOREGROUND,
  SECONDARY,
  SURFACE,
  WARNING,
  formatSize
} from '../view/Theme';

enum Draft {
  None,
  Folder,
  Text,
  Rename
}

const TABS: string[] = ['files', 'storage', 'vault', 'suggest'];
const TAB_LABELS: Record<string, string> = {
  'files': '文件',
  'storage': '存储',
  'vault': '保险箱',
  'suggest': '建议'
};

/**
 * 扩展名 → MIME。分享时告诉系统该用哪类应用打开。
 * 不用 uniformTypeDescriptor：它从 API 11 才有，而工程的兼容版本是 OpenHarmony 4.0（API 10）。
 */
const MIME_BY_EXTENSION: Record<string, string> = {
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.png': 'image/png',
  '.gif': 'image/gif',
  '.bmp': 'image/bmp',
  '.webp': 'image/webp',
  '.heic': 'image/heic',
  '.svg': 'image/svg+xml',
  '.txt': 'text/plain',
  '.log': 'text/plain',
  '.md': 'text/plain',
  '.csv': 'text/csv',
  '.html': 'text/html',
  '.htm': 'text/html',
  '.xml': 'text/xml',
  '.json': 'application/json',
  '.pdf': 'application/pdf',
  '.doc': 'application/msword',
  '.docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  '.xls': 'application/vnd.ms-excel',
  '.xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  '.ppt': 'application/vnd.ms-powerpoint',
  '.pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  '.mp3': 'audio/mpeg',
  '.wav': 'audio/wav',
  '.flac': 'audio/flac',
  '.aac': 'audio/aac',
  '.m4a': 'audio/mp4',
  '.ogg': 'audio/ogg',
  '.mp4': 'video/mp4',
  '.mkv': 'video/x-matroska',
  '.avi': 'video/x-msvideo',
  '.mov': 'video/quicktime',
  '.webm': 'video/webm',
  '.3gp': 'video/3gpp',
  '.zip': 'application/zip',
  '.rar': 'application/vnd.rar',
  '.7z': 'application/x-7z-compressed',
  '.tar': 'application/x-tar',
  '.gz': 'application/gzip'
};

function mimeOf(name: string): string {
  const dot = name.lastIndexOf('.');
  if (dot <= 0) {
    return 'application/octet-stream';
  }
  return MIME_BY_EXTENSION[name.substring(dot).toLowerCase()] ?? 'application/octet-stream';
}

@Entry
@Component
struct Index {
  @StorageProp('fileboxRequest') @Watch('onRequest') request: number = 0;
  @StorageProp('fileboxTab') requestedTab: string = '';
  @StorageProp('fileboxOpenPath') requestedPath: string = '';
  @StorageProp('fileboxFocusSearch') requestedFocus: boolean = false;

  @State private tab: string = 'files';
  @State private category: string = ALL_FILES;
  @State private query: string = '';
  @State private directory: string = '';
  @State private devicePath: string = '';
  @State private wide: boolean = false;
  @State private ready: boolean = false;
  @State private busy: boolean = false;
  @State private status: string = '';
  @State private draft: Draft = Draft.None;
  @State private draftName: string = '';
  @State private pending: LibraryEntry | undefined = undefined;
  @State private moving: boolean = false;
  @State private entryCount: number = 0;
  @State private panelRevision: number = 0;
  @State private thumbVersion: number = 0;
  @State private storageRoots: string[] = [];

  private readonly source: FileDataSource = new FileDataSource();
  private readonly thumbnails: ThumbnailCache = new ThumbnailCache();
  private readonly recents: RecentStore = new RecentStore();
  private editing: LibraryEntry | undefined = undefined;
  private library: FileLibrary | undefined = undefined;
  private deviceDirectory: DeviceDirectory | undefined = undefined;
  private vault: Vault | undefined = undefined;
  private revision: number = 0;
  private searchTimer: number = -1;
  /** 卡片要求把光标放进搜索框；冷启动时窗口可能还没拿到焦点，所以允许补试一次。 */
  private pendingFocus: boolean = false;

  aboutToAppear(): void {
    this.initialize();
  }

  aboutToDisappear(): void {
    clearTimeout(this.searchTimer);
    this.revision++;
    this.thumbnails.clear();
  }

  private context(): common.UIAbilityContext {
    // getUIContext().getHostContext() 从 API 12 才有，低版本用 getContext(this)（API 9 起）。
    return (apiLevel() >= 12 ? this.getUIContext().getHostContext() : getContext(this)) as common.UIAbilityContext;
  }

  private async initialize(): Promise<void> {
    this.ready = false;
    this.status = '';
    try {
      const context = this.context();
      const library = new FileLibrary(context.filesDir);
      await library.initialize();
      const vault = new Vault(context.filesDir);
      await vault.initialize();
      this.recents.initialize(context);

      this.library = library;
      this.vault = vault;
      this.directory = library.root;
      this.storageRoots = [library.root];
      this.ready = true;
      await this.refresh();
      this.onRequest();
    } catch (error) {
      this.status = '文件库初始化失败，请重试。';
    }
  }

  /** 卡片路由回来后的入口：切页签、按路径打开文件、把光标放进搜索框。 */
  private onRequest(): void {
    if (this.request === 0 || !this.ready) {
      return;
    }
    if (TABS.includes(this.requestedTab)) {
      this.tab = this.requestedTab;
    }
    if (this.requestedPath.length > 0) {
      this.openPath(this.requestedPath);
      AppStorage.setOrCreate('fileboxOpenPath', '');
    }
    if (this.requestedFocus) {
      this.tab = 'files';
      AppStorage.setOrCreate('fileboxFocusSearch', false);
      // 搜索框要等页签切换后才会挂载，延后一帧再抢焦点；冷启动时窗口可能还没激活，700ms 再补一次。
      this.pendingFocus = true;
      setTimeout(() => {
        this.tryFocusSearch();
      }, 180);
      setTimeout(() => {
        this.tryFocusSearch();
        this.pendingFocus = false;
      }, 700);
    }
  }

  private tryFocusSearch(): void {
    if (!this.pendingFocus) {
      return;
    }
    focusControl.requestFocus('fileSearch');
  }

  private async refresh(): Promise<void> {
    const library = this.library;
    if (!library) {
      return;
    }
    const current = ++this.revision;
    try {
      const device = this.deviceDirectory;
      const entries = this.devicePath && device ?
        await device.list(this.devicePath, this.query, this.category) :
        await library.list(this.directory, this.query, this.category);
      if (current === this.revision) {
        this.source.reset(entries);
        this.entryCount = entries.length;
      }
    } catch (error) {
      if (current === this.revision) {
        this.source.reset([]);
        this.entryCount = 0;
        this.status = this.devicePath ? '读取设备目录失败，请重新选择授权目录。' : '读取目录失败，请重试。';
      }
    }
  }

  private search(value: string): void {
    this.query = value;
    this.revision++;
    clearTimeout(this.searchTimer);
    this.searchTimer = setTimeout(() => {
      this.refresh();
    }, 140);
  }

  private clearView(): void {
    this.category = ALL_FILES;
    this.query = '';
    this.status = '';
    this.draft = Draft.None;
    this.editing = undefined;
    this.revision++;
    clearTimeout(this.searchTimer);
  }

  private browse(path: string): void {
    if (this.devicePath) {
      this.devicePath = path;
    } else {
      this.directory = path;
    }
    this.clearView();
    this.refresh();
  }

  private async selectDeviceDirectory(): Promise<void> {
    if (!canIUse('SystemCapability.FileManagement.UserFileService.FolderSelection')) {
      this.status = '此设备未开放目录选择，仍可使用「导入文件」授权单个文件。';
      return;
    }
    await this.operate(async (): Promise<string> => {
      const options = new picker.DocumentSelectOptions();
      options.selectMode = picker.DocumentSelectMode.FOLDER;
      options.maxSelectNumber = 1;
      const selected = await new picker.DocumentViewPicker(this.context()).select(options);
      if (selected.length === 0) {
        return '未获得目录授权。可以通过「导入文件」选择具体文件。';
      }
      const device = new DeviceDirectory(selected[0]);
      const firstPage = await device.list(device.root, '', ALL_FILES);
      this.clearView();
      this.deviceDirectory = device;
      this.devicePath = device.root;
      this.source.reset(firstPage);
      this.entryCount = firstPage.length;
      this.storageRoots = [this.library?.root ?? '', device.root];
      return '已授权浏览所选目录';
    });
  }

  private exitDeviceDirectory(): void {
    this.devicePath = '';
    this.deviceDirectory = undefined;
    this.storageRoots = this.library ? [this.library.root] : [];
    this.clearView();
    this.refresh();
  }

  private hasParent(): boolean {
    const device = this.deviceDirectory;
    return this.devicePath && device ?
      this.devicePath !== device.root : this.directory !== this.library?.root;
  }

  private browseParent(): void {
    if (!this.hasParent()) {
      return;
    }
    const current = this.devicePath || this.directory;
    this.browse(current.substring(0, current.lastIndexOf('/')));
  }

  private chooseCategory(category: string): void {
    this.category = category;
    this.status = '';
    this.refresh();
  }

  private pathLabel(): string {
    if (this.devicePath && this.deviceDirectory) {
      return '设备 / ' + this.deviceDirectory.name + this.devicePath.substring(this.deviceDirectory.root.length);
    }
    return this.library ? '文件库' + this.directory.substring(this.library.root.length) : '文件库';
  }

  private fileLabel(entry: LibraryEntry): string {
    const base = entry.isDirectory ? '文件夹' : entry.category + ' · ' + formatSize(entry.size);
    if (this.query.trim().length > 0 || this.category !== ALL_FILES) {
      const device = this.deviceDirectory;
      const parent = entry.path.substring(0, entry.path.lastIndexOf('/'));
      if (device && this.devicePath) {
        return base + '  /  ' + device.name + parent.substring(device.root.length);
      }
      if (this.library) {
        return base + '  /  文件库' + parent.substring(this.library.root.length);
      }
    }
    return base;
  }

  private async operate(action: () => Promise<string>): Promise<void> {
    if (this.busy || !this.ready) {
      return;
    }
    this.busy = true;
    try {
      const result = await action();
      if (result) {
        this.status = result;
      }
      // 文件内容可能变了，缩略图缓存必须作废，否则列表会继续显示旧图。
      this.thumbnails.clear();
      this.thumbVersion++;
      this.panelRevision++;
      await this.refresh();
    } catch (error) {
      if (error instanceof LibraryError || error instanceof VaultError) {
        this.status = error.message;
      } else {
        this.status = '文件操作失败，请检查存储空间后重试。';
      }
    } finally {
      this.busy = false;
    }
  }

  private openDraft(mode: Draft, entry?: LibraryEntry): void {
    this.draft = mode;
    this.editing = entry;
    this.draftName = entry?.name ?? '';
    this.status = '';
  }

  private commitDraft(): void {
    const library = this.library;
    if (!library || this.draft === Draft.None) {
      return;
    }
    const mode = this.draft;
    const editing = this.editing;
    const directory = this.directory;
    const name = this.draftName;
    this.operate(async (): Promise<string> => {
      if (mode === Draft.Rename) {
        if (!editing) {
          throw new LibraryError('请重新选择要重命名的项目。');
        }
        await library.rename(editing, name);
        if (this.pending?.path === editing.path || this.pending?.path.startsWith(editing.path + '/')) {
          this.pending = undefined;
        }
      } else {
        await library.create(directory, name, mode === Draft.Folder);
      }
      this.draft = Draft.None;
      this.editing = undefined;
      return mode === Draft.Rename ? '已重命名' : '已新建';
    });
  }

  private async importFiles(): Promise<void> {
    const library = this.library;
    if (!library) {
      return;
    }
    const target = this.directory;
    await this.operate(async (): Promise<string> => {
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 64;
      const uris = await new picker.DocumentViewPicker(this.context()).select(options);
      let imported = 0;
      for (const uri of uris) {
        try {
          await library.importFile(uri, target);
          imported++;
        } catch (error) {
          continue;
        }
      }
      if (!uris.length) {
        return '';
      }
      if (imported === uris.length) {
        return '已导入 ' + imported.toString() + ' 项';
      }
      return '已导入 ' + imported.toString() + ' 项，' + (uris.length - imported).toString() + ' 项未能导入';
    });
  }

  private importDeviceFile(entry: LibraryEntry): void {
    const device = this.deviceDirectory;
    const library = this.library;
    const target = this.directory;
    if (!device || !library) {
      return;
    }
    this.operate(async (): Promise<string> => {
      await library.importFile(device.fileUri(entry.path), target);
      return '已导入文件库';
    });
  }

  private place(entry: LibraryEntry, move: boolean): void {
    this.pending = entry;
    this.moving = move;
    this.status = '';
  }

  private paste(): void {
    const entry = this.pending;
    const library = this.library;
    if (!entry || !library) {
      return;
    }
    const move = this.moving;
    const target = this.directory;
    this.operate(async (): Promise<string> => {
      await library.transfer(entry, target, move);
      this.pending = undefined;
      return move ? '已移动' : '已复制';
    });
  }

  private async confirmRemove(entry: LibraryEntry): Promise<void> {
    const library = this.library;
    if (!library || this.busy) {
      return;
    }
    const options: promptAction.ShowDialogOptions = {
      title: '删除项目',
      message: entry.isDirectory ? '删除「' + entry.name + '」及其中的文件？' : '删除「' + entry.name + '」？',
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
    await this.operate(async (): Promise<string> => {
      await library.remove(entry);
      await this.recents.forget(entry.path);
      if (this.pending?.path === entry.path || this.pending?.path.startsWith(entry.path + '/')) {
        this.pending = undefined;
      }
      return '已删除';
    });
  }

  /** 加密移入保险箱：先加密落盘再删原件，中途失败不会丢文件。 */
  private sealToVault(entry: LibraryEntry): void {
    const vault = this.vault;
    const library = this.library;
    if (!vault || !library || entry.isDirectory) {
      return;
    }
    this.operate(async (): Promise<string> => {
      if (!vault.isUnlocked()) {
        throw new VaultError('请先到「保险箱」页解锁加密空间。');
      }
      await vault.add(entry.path, entry.name);
      await library.remove(entry);
      await this.recents.forget(entry.path);
      return '已加密移入保险箱';
    });
  }

  private share(entry: LibraryEntry, chooseApp: boolean): void {
    const library = this.library;
    if (!library) {
      return;
    }
    const device = this.devicePath ? this.deviceDirectory : undefined;
    this.operate(async (): Promise<string> => {
      const mimeType = mimeOf(entry.name);
      const uri = device ? await device.shareCopy(entry.path, this.context().cacheDir) : library.shareUri(entry.path);
      const request: Want = {
        action: 'ohos.want.action.viewData',
        uri,
        type: mimeType,
        flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION,
        parameters: { 'ohos.ability.params.showDefaultPicker': chooseApp }
      };
      // 只有真正交给系统打开成功才记为「打开过」，否则建议页会被失败记录污染。
      try {
        await this.context().startAbility(request);
      } catch (error) {
        throw new LibraryError('系统没有可打开此文件的应用，可以选择导出副本。');
      }
      await this.recents.record(entry.path, entry.name, entry.category);
      return '';
    });
  }

  /** 建议页和卡片都可能按路径直接打开文件，这里按路径还原出一个条目再走统一的打开流程。 */
  private async openPath(path: string): Promise<void> {
    try {
      const stat = await fileIo.lstat(path);
      if (!stat.isFile()) {
        this.status = '该文件已不存在。';
        return;
      }
      const name = path.substring(path.lastIndexOf('/') + 1);
      this.tab = 'files';
      this.share({
        path: path,
        name: name,
        isDirectory: false,
        category: classify(name),
        size: stat.size
      }, false);
    } catch (error) {
      this.status = '该文件已不存在。';
    }
  }

  private exportFile(entry: LibraryEntry): void {
    const library = this.library;
    if (!library) {
      return;
    }
    this.operate(async (): Promise<string> => {
      const options = new picker.DocumentSaveOptions();
      options.newFileNames = [entry.name];
      const result = await new picker.DocumentViewPicker(this.context()).save(options);
      if (!result.length) {
        return '';
      }
      await library.exportFile(entry, result[0]);
      return '已导出副本';
    });
  }

  private menu(entry: LibraryEntry): MenuElement[] {
    if (this.devicePath) {
      return [
        { value: '导入到文件库', action: () => this.importDeviceFile(entry) },
        { value: '分享至应用', action: () => this.share(entry, true) }
      ];
    }
    const options: MenuElement[] = [
      { value: '重命名', action: () => this.openDraft(Draft.Rename, entry) },
      { value: '复制', action: () => this.place(entry, false) },
      { value: '移动', action: () => this.place(entry, true) }
    ];
    if (!entry.isDirectory) {
      options.push({ value: '加密到保险箱', action: () => this.sealToVault(entry) });
      options.push({ value: '分享至应用', action: () => this.share(entry, true) });
      options.push({ value: '导出副本', action: () => this.exportFile(entry) });
    }
    options.push({ value: '删除', action: () => { this.confirmRemove(entry); } });
    return options;
  }

  @Builder
  private tabBar() {
    Row({ space: 8 }) {
      ForEach(TABS, (item: string) => {
        Button(TAB_LABELS[item])
          .fontSize(14)
          .fontColor(this.tab === item ? BACKGROUND : FOREGROUND)
          .backgroundColor(this.tab === item ? ACCENT : CONTROL)
          .borderRadius(8)
          .height(40)
          .layoutWeight(1)
          .onClick(() => {
            this.tab = item;
            this.status = '';
          })
      }, (item: string) => item)
    }.width('100%')
  }

  @Builder
  private categoryButton(category: string) {
    Button(category)
      .fontSize(14)
      .fontColor(this.category === category ? BACKGROUND : FOREGROUND)
      .backgroundColor(this.category === category ? ACCENT : CONTROL)
      .borderRadius(8)
      .height(42)
      .padding({ left: 16, right: 16 })
      .constraintSize({ minWidth: this.wide ? 126 : 64 })
      .onClick(() => this.chooseCategory(category))
  }

  @Builder
  private draftPanel() {
    Column({ space: 9 }) {
      Text(this.draft === Draft.Rename ? '重命名' : this.draft === Draft.Folder ? '新建文件夹' : '新建文本')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(FOREGROUND)
      Row({ space: 8 }) {
        TextInput({ text: this.draftName, placeholder: '输入名称' })
          .fontColor(FOREGROUND)
          .placeholderColor(SECONDARY)
          .height(42)
          .layoutWeight(1)
          .backgroundColor(BACKGROUND)
          .onChange((value: string) => { this.draftName = value; })
          .onSubmit(() => this.commitDraft())
        Button('确认')
          .fontColor(BACKGROUND)
          .backgroundColor(ACCENT)
          .enabled(!this.busy)
          .onClick(() => this.commitDraft())
        Button('取消')
          .fontColor(FOREGROUND)
          .backgroundColor(CONTROL)
          .onClick(() => { this.draft = Draft.None; })
      }.width('100%')
    }.width('100%').alignItems(HorizontalAlign.Start).padding(12).backgroundColor(SURFACE).borderRadius(10)
  }

  @Builder
  private fileRow(entry: LibraryEntry) {
    Row({ space: 10 }) {
      Row({ space: 11 }) {
        ThumbnailView({
          path: entry.path,
          category: entry.category,
          isDirectory: entry.isDirectory,
          version: this.thumbVersion,
          cache: this.thumbnails
        })

        Column({ space: 5 }) {
          Text(entry.name).fontSize(16).fontColor(FOREGROUND).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
          Text(this.fileLabel(entry)).fontSize(12).fontColor(SECONDARY).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      }.layoutWeight(1).height(52).onClick(() => {
        if (entry.isDirectory) {
          this.browse(entry.path);
        } else {
          this.share(entry, false);
        }
      })

      if (!this.devicePath || !entry.isDirectory) {
        Button('操作')
          .fontSize(13)
          .fontColor(FOREGROUND)
          .backgroundColor(CONTROL)
          .borderRadius(7)
          .height(36)
          .enabled(!this.busy)
          .bindMenu(this.menu(entry))
      }
    }.height(62).width('100%').padding({ left: 12, right: 12 })
      .backgroundColor(SURFACE).borderRadius(9)
  }

  @Builder
  private libraryPanel() {
    Column({ space: 11 }) {
      TextInput({ text: this.query, placeholder: '按文件名搜索' })
        .id('fileSearch')
        .fontColor(FOREGROUND)
        .placeholderColor(SECONDARY)
        .height(44)
        .width('100%')
        .backgroundColor(SURFACE)
        .onChange((value: string) => this.search(value))
        .onFocus(() => {
          // 光标已经进来，卡片路由要求的抢焦完成，后面的补试不必再跑。
          this.pendingFocus = false;
        })

      Row({ space: 8 }) {
        if (this.hasParent()) {
          Button('上一级')
            .fontSize(12).fontColor(FOREGROUND).backgroundColor(CONTROL).height(34)
            .onClick(() => this.browseParent())
        }
        Text(this.pathLabel())
          .fontColor(SECONDARY).fontSize(13).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.devicePath) {
          Button('更换目录')
            .fontColor(FOREGROUND).fontSize(13).backgroundColor(CONTROL).height(34)
            .enabled(!this.busy).onClick(() => this.selectDeviceDirectory())
        } else {
          Button('新建')
            .fontColor(FOREGROUND).fontSize(13).backgroundColor(CONTROL).height(34)
            .enabled(this.ready && !this.busy)
            .bindMenu([
              { value: '新建文件夹', action: () => this.openDraft(Draft.Folder) },
              { value: '新建文本', action: () => this.openDraft(Draft.Text) }
            ])
        }
      }.width('100%')

      if (this.draft !== Draft.None) {
        this.draftPanel()
      }
      if (this.pending && !this.devicePath) {
        Row({ space: 8 }) {
          Text((this.moving ? '移动 ' : '复制 ') + this.pending.name)
            .fontSize(13).fontColor(ACCENT).layoutWeight(1).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Button('粘贴到此处').fontSize(12).backgroundColor(ACCENT).fontColor(BACKGROUND)
            .height(34).enabled(!this.busy).onClick(() => this.paste())
          Button('取消').fontSize(12).fontColor(FOREGROUND).backgroundColor(CONTROL)
            .height(34).onClick(() => { this.pending = undefined; })
        }.width('100%').padding(9).backgroundColor(SURFACE).borderRadius(8)
      }

      if (this.status) {
        Text(this.status).fontColor(ACCENT).fontSize(13).width('100%').padding({ left: 2, right: 2 })
      }

      if (this.entryCount === 0) {
        Column({ space: 9 }) {
          Text(this.ready ? (this.query.trim() || this.category !== ALL_FILES ? '没有匹配的文件' : '此目录为空') : '正在读取文件库')
            .fontSize(17).fontColor(FOREGROUND)
          if (this.ready && !this.devicePath && !this.query.trim() && this.category === ALL_FILES) {
            Text('导入文件，或新建文件夹和文本。').fontSize(13).fontColor(SECONDARY)
          }
          if (!this.ready && this.status) {
            Button('重试').backgroundColor(ACCENT).fontColor(BACKGROUND).onClick(() => this.initialize())
          }
        }.justifyContent(FlexAlign.Center).width('100%').layoutWeight(1).backgroundColor(SURFACE).borderRadius(10)
      } else {
        List({ space: 7 }) {
          LazyForEach(this.source, (entry: LibraryEntry) => {
            ListItem() {
              this.fileRow(entry)
            }
          }, (entry: LibraryEntry) => entry.path)
        }
        .width('100%')
        .layoutWeight(1)
        .cachedCount(6)
        .scrollBar(BarState.Auto)
      }
    }.alignItems(HorizontalAlign.Start).layoutWeight(1).height('100%')
  }

  build() {
    Column({ space: 13 }) {
      Row({ space: 8 }) {
        Text('文件匣').fontSize(25).fontWeight(FontWeight.Bold).fontColor(FOREGROUND).layoutWeight(1)
        if (this.tab === 'files') {
          Button(this.devicePath ? '文件库' : '设备目录')
            .fontSize(13).fontColor(FOREGROUND).backgroundColor(CONTROL)
            .height(42).borderRadius(8).padding({ left: 10, right: 10 })
            .enabled(this.ready && !this.busy)
            .onClick(() => {
              if (this.devicePath) {
                this.exitDeviceDirectory();
              } else {
                this.selectDeviceDirectory();
              }
            })
          Button('导入文件')
            .fontSize(14).fontWeight(FontWeight.Medium).fontColor(BACKGROUND).backgroundColor(ACCENT)
            .borderRadius(8).height(42).padding({ left: 17, right: 17 })
            .enabled(this.ready && !this.busy)
            .onClick(() => this.importFiles())
        }
      }.width('100%')

      this.tabBar()
      Divider().color(BORDER).strokeWidth(1)

      // 四个页签的内容都放进这个占满剩余空间的容器。面板根节点写的是 height('100%')，
      // 百分比按父容器总高度计算，直接挂在根 Column 下会把标题和页签的高度也算进去，底部内容被挤出屏幕。
      Column() {
        if (this.tab === 'storage') {
          StoragePanel({
            roots: this.storageRoots,
            revision: this.panelRevision,
            stagingPrefix: STAGING_PREFIX,
            onCleaned: () => {
              this.thumbnails.clear();
              this.thumbVersion++;
              this.refresh();
            }
          })
        } else if (this.tab === 'vault') {
          VaultPanel({
            revision: this.panelRevision,
            restoreDirectory: this.library?.root ?? '',
            vault: this.vault,
            onRestored: () => {
              this.thumbnails.clear();
              this.thumbVersion++;
              this.panelRevision++;
              this.refresh();
            }
          })
        } else if (this.tab === 'suggest') {
          SuggestPanel({
            revision: this.panelRevision,
            store: this.recents,
            onOpen: (path: string) => {
              this.openPath(path);
            }
          })
        } else if (this.wide) {
          Row({ space: 18 }) {
            Column({ space: 8 }) {
              Text('分类').fontSize(13).fontColor(SECONDARY).width('100%').padding({ left: 6, bottom: 3 })
              ForEach(FILE_CATEGORIES, (category: string) => {
                this.categoryButton(category)
              }, (category: string) => category)
            }.width(148).height('100%').alignItems(HorizontalAlign.Start).padding(10).backgroundColor(SURFACE)
              .borderRadius(10)
            this.libraryPanel()
          }.alignItems(VerticalAlign.Top).width('100%').layoutWeight(1)
        } else {
          Scroll() {
            Row({ space: 8 }) {
              ForEach(FILE_CATEGORIES, (category: string) => {
                this.categoryButton(category)
              }, (category: string) => category)
            }.height(44)
          }.width('100%').scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
          this.libraryPanel()
        }
      }
      .width('100%')
      .layoutWeight(1)
    }
    .onAreaChange((previous: Area, current: Area) => {
      this.wide = Number(current.width) >= 720;
    })
    .width('100%').height('100%').padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .backgroundColor(BACKGROUND)
  }
}
