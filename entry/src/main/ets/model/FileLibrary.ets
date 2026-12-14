import { fileIo, fileUri } from '@kit.CoreFileKit';

export const ALL_FILES: string = '全部';
export const FILE_CATEGORIES: string[] = [ALL_FILES, '图片', '文档', '音频', '视频', '压缩包', '其他'];
export const STAGING_PREFIX = '.filebox-part-';

export interface LibraryEntry {
  path: string;
  name: string;
  isDirectory: boolean;
  category: string;
  size: number;
}

export class LibraryError extends Error {}

export function classify(name: string): string {
  const extension = name.substring(name.lastIndexOf('.') + 1).toLowerCase();
  if (name.lastIndexOf('.') < 1) {
    return '其他';
  }
  if (['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'svg', 'avif', 'tif', 'tiff'].includes(extension)) {
    return '图片';
  }
  if (['txt', 'pdf', 'doc', 'docx', 'odt', 'rtf', 'md', 'csv', 'xls', 'xlsx', 'ppt', 'pptx',
    'epub', 'json', 'xml', 'log'].includes(extension)) {
    return '文档';
  }
  if (['mp3', 'wav', 'flac', 'aac', 'm4a', 'ogg', 'opus', 'wma'].includes(extension)) {
    return '音频';
  }
  if (['mp4', 'mkv', 'mov', 'avi', 'webm', 'm4v', 'wmv', 'ts'].includes(extension)) {
    return '视频';
  }
  if (['zip', '7z', 'rar', 'tar', 'gz', 'bz2', 'xz', 'tgz'].includes(extension)) {
    return '压缩包';
  }
  return '其他';
}


async function listEntries(base: string, search: string, category: string): Promise<LibraryEntry[]> {
  const term = search.trim().toLowerCase();
  const filtered = term.length > 0 || category !== ALL_FILES;
  const names = await fileIo.listFile(base, { recursion: filtered });
  const entries: LibraryEntry[] = [];

  for (const rawName of names) {
    const relative = rawName.startsWith('/') ? rawName.substring(1) : rawName;
    if (relative.split('/').some((part: string) => part.length === 0 || part === '.' ||
      part === '..' || part.startsWith(STAGING_PREFIX))) {
      continue;
    }

    const path = base + '/' + relative;
    const name = relative.substring(relative.lastIndexOf('/') + 1);
    const kind = classify(name);
    if ((term && !name.toLowerCase().includes(term)) || (category !== ALL_FILES && kind !== category)) {
      continue;
    }

    const stat = await fileIo.lstat(path);
    if (stat.isSymbolicLink() || (!stat.isDirectory() && !stat.isFile())) {
      continue;
    }
    entries.push({
      path,
      name,
      isDirectory: stat.isDirectory(),
      category: stat.isDirectory() ? '文件夹' : kind,
      size: stat.size
    });
  }

  entries.sort((left: LibraryEntry, right: LibraryEntry): number => {
    if (left.isDirectory !== right.isDirectory) {
      return left.isDirectory ? -1 : 1;
    }
    return left.name.localeCompare(right.name);
  });
  return entries;
}

async function copyAuthorizedFile(uri: string, destination: string): Promise<void> {
  const source = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
  try {
    await fileIo.copyFile(source.fd, destination);
  } finally {
    await fileIo.close(source);
  }
}

export class DeviceDirectory {
  readonly root: string;
  readonly name: string;
  private readonly uri: string;

  constructor(uri: string) {
    if (!uri.startsWith('file://') || /[?#]/.test(uri)) {
      throw new LibraryError('系统返回的目录地址不可用。');
    }

    const folder = new fileUri.FileUri(uri);
    const path = folder.path.replace(/\/+$/, '');
    if (path.length < 2 || !path.startsWith('/') ||
      path.substring(1).split('/').some((part: string) => part.length === 0 || part === '.' || part === '..')) {
      throw new LibraryError('系统返回的目录地址不可用。');
    }

    this.root = path;
    this.name = folder.name || '已授权目录';
    this.uri = uri.replace(/\/+$/, '');
  }

  async list(directory: string, search: string, category: string): Promise<LibraryEntry[]> {
    const base = search.trim() || category !== ALL_FILES ? this.root : directory;
    this.validatePath(base, true);
    return listEntries(base, search, category);
  }

  fileUri(path: string): string {
    this.validatePath(path, false);
    const parts = path.substring(this.root.length + 1).split('/');
    return this.uri + '/' + parts.map((part: string) => encodeURIComponent(part)).join('/');
  }

  async shareCopy(path: string, cacheDir: string): Promise<string> {
    const source = this.fileUri(path);
    const folder = await fileIo.mkdtemp(cacheDir + '/filebox-share-XXXXXX');
    const copy = folder + path.substring(path.lastIndexOf('/'));
    try {
      // 系统允许向接收应用授权本应用沙箱中的文件。
      await copyAuthorizedFile(source, copy);
      return fileUri.getUriFromPath(copy);
    } catch (error) {
      await fileIo.rmdir(folder);
      throw new LibraryError('无法准备分享副本，请重新选择目录并检查存储空间。');
    }
  }

  private validatePath(path: string, allowRoot: boolean): void {
    if (allowRoot && path === this.root) {
      return;
    }
    if (!path.startsWith(this.root + '/') || path.substring(this.root.length + 1)
      .split('/').some((part: string) => part.length === 0 || part === '.' || part === '..')) {
      throw new LibraryError('请选择授权目录中的项目。');
    }
  }
}

export class FileLibrary {
  readonly root: string;

  constructor(filesDir: string) {
    this.root = filesDir + '/library';
  }

  async initialize(): Promise<void> {
    if (!(await fileIo.access(this.root))) {
      await fileIo.mkdir(this.root, true);
      return;
    }
    const stat = await fileIo.lstat(this.root);
    if (!stat.isDirectory() || stat.isSymbolicLink()) {
      throw new LibraryError('文件库路径不可用。');
    }
  }

  async list(directory: string, search: string, category: string): Promise<LibraryEntry[]> {
    const base = search.trim() || category !== ALL_FILES ? this.root : directory;
    this.ensureInside(base, true);
    return listEntries(base, search, category);
  }

  async create(directory: string, inputName: string, isDirectory: boolean): Promise<void> {
    this.ensureInside(directory, true);
    let name = this.validateName(inputName);
    if (!isDirectory && !name.toLowerCase().endsWith('.txt')) {
      name = this.validateName(name + '.txt');
    }

    const path = directory + '/' + name;
    await this.ensureAvailable(path);
    if (isDirectory) {
      await fileIo.mkdir(path);
    } else {
      const file = await fileIo.open(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY);
      await fileIo.close(file);
    }
  }

  async rename(entry: LibraryEntry, inputName: string): Promise<void> {
    this.ensureInside(entry.path);
    const name = this.validateName(inputName);
    if (entry.name === name) {
      return;
    }
    const destination = this.parent(entry.path) + '/' + name;
    await this.ensureAvailable(destination);
    await fileIo.rename(entry.path, destination);
  }

  async transfer(entry: LibraryEntry, directory: string, move: boolean): Promise<void> {
    this.ensureInside(entry.path);
    this.ensureInside(directory, true);
    if (entry.isDirectory && (directory === entry.path || directory.startsWith(entry.path + '/'))) {
      throw new LibraryError('请选择该文件夹之外的目标目录。');
    }

    const destination = directory + '/' + entry.name;
    if (move && destination === entry.path) {
      throw new LibraryError('文件已在当前目录。');
    }
    await this.ensureAvailable(destination);
    if (move) {
      await fileIo.rename(entry.path, destination);
      return;
    }

    const staging = await this.createStaging();
    try {
      const stagedFile = staging + '/' + entry.name;
      if (entry.isDirectory) {
        await fileIo.copyDir(entry.path, staging, 0);
      } else {
        await fileIo.copyFile(entry.path, stagedFile);
      }
      await fileIo.rename(stagedFile, destination);
    } finally {
      await fileIo.rmdir(staging);
    }
  }

  async remove(entry: LibraryEntry): Promise<void> {
    this.ensureInside(entry.path);
    if (entry.isDirectory) {
      await fileIo.rmdir(entry.path);
    } else {
      await fileIo.unlink(entry.path);
    }
  }

  async importFile(uri: string, directory: string): Promise<void> {
    this.ensureInside(directory, true);
    const name = this.validateName(new fileUri.FileUri(uri).name);
    const destination = await this.availableImportPath(directory, name);
    const staging = await this.createStaging();

    try {
      const stagedFile = staging + '/' + name;
      await copyAuthorizedFile(uri, stagedFile);
      await fileIo.rename(stagedFile, destination);
    } finally {
      await fileIo.rmdir(staging);
    }
  }

  async exportFile(entry: LibraryEntry, uri: string): Promise<void> {
    this.ensureInside(entry.path);
    const destination = await fileIo.open(uri, fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      await fileIo.copyFile(entry.path, destination.fd);
    } finally {
      await fileIo.close(destination);
    }
  }

  shareUri(path: string): string {
    this.ensureInside(path);
    return fileUri.getUriFromPath(path);
  }

  parent(path: string): string {
    this.ensureInside(path);
    return path.substring(0, path.lastIndexOf('/'));
  }

  private ensureInside(path: string, allowRoot: boolean = false): void {
    if (path === this.root && allowRoot) {
      return;
    }
    if (!path.startsWith(this.root + '/') || path.substring(this.root.length + 1)
      .split('/').some((part: string) => part.length === 0 || part === '.' || part === '..')) {
      throw new LibraryError('无法访问此路径。');
    }
  }

  private validateName(input: string): string {
    const name = input.trim();
    if (name.length === 0 || name.length > 80 || name === '.' || name === '..' ||
      name.startsWith(STAGING_PREFIX) || /[\\/\x00-\x1f]/.test(name)) {
      throw new LibraryError('请输入 1 至 80 个字符的有效名称，名称中不能包含斜杠。');
    }
    return name;
  }

  private async ensureAvailable(path: string): Promise<void> {
    if (await fileIo.access(path)) {
      throw new LibraryError('此处已存在同名项目。');
    }
  }

  private async availableImportPath(directory: string, name: string): Promise<string> {
    const initial = directory + '/' + name;
    if (!(await fileIo.access(initial))) {
      return initial;
    }

    const extensionIndex = name.lastIndexOf('.');
    const stem = extensionIndex > 0 ? name.substring(0, extensionIndex) : name;
    const extension = extensionIndex > 0 ? name.substring(extensionIndex) : '';
    for (let count = 2; count < 1000; count++) {
      const candidate = directory + '/' + stem + ' (' + count.toString() + ')' + extension;
      if (!(await fileIo.access(candidate))) {
        return candidate;
      }
    }
    throw new LibraryError('同名副本过多，请先整理目标目录。');
  }

  private async createStaging(): Promise<string> {
    const directory = this.root + '/' + STAGING_PREFIX + Date.now().toString() + '-' +
      Math.random().toString(36).substring(2);
    await fileIo.mkdir(directory);
    return directory;
  }
}
