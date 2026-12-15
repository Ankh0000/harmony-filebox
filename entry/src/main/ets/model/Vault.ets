import { fileIo } from '@kit.CoreFileKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { apiLevel } from '../common/Compat';
import { classify } from './FileLibrary';
import { pbkdf2HmacSha256 } from './Pbkdf2';

/** 把异常翻译成一行可读文本，BusinessError 还要带上错误码。 */
export function describeError(error: Object | null | undefined): string {
  if (error === null || error === undefined) {
    return '未知错误';
  }
  const candidate = error as Record<string, Object>;
  const name = typeof candidate.name === 'string' ? candidate.name : 'Error';
  const message = typeof candidate.message === 'string' ? candidate.message : String(error);
  const code = candidate.code !== undefined ? ' code=' + String(candidate.code) : '';
  return name + ': ' + message + code;
}

/**
 * 加密空间：文件以 AES-256-GCM 整体加密后存进应用沙箱，密钥由密码经 PBKDF2 派生，密钥只驻留内存。
 * 落盘格式固定为 IV(12) | 密文 | 认证标签(16)，认证标签由框架在 doFinal 阶段产出，
 * 解密时把标签交回 doFinal 做完整性校验，密码错或文件被篡改都会在这里失败。
 */

export interface VaultItem {
  id: string;
  name: string;
  category: string;
  size: number;
  addedAt: number;
}

export class VaultError extends Error {}

interface VaultIndex {
  version: number;
  items: VaultItem[];
}

const VAULT_DIR = 'vault';
const INDEX_NAME = 'index.json';
const SALT_NAME = 'salt.bin';
const VERIFIER_NAME = 'verifier.bin';
const SEALED_SUFFIX = '.fbx';
const ITERATIONS = 100000;
const KEY_SIZE = 32;
const KDF_ALGORITHM = 'PBKDF2|SHA256';
const KDF_SPEC_NAME = 'PBKDF2';
const GCM_SPEC_NAME = 'GcmParamsSpec';
const IV_SIZE = 12;
const TAG_SIZE = 16;
const SALT_SIZE = 16;
/** 整体读入内存加密，单文件上限 100 MB，超出直接拒绝而不是悄悄降级。 */
const MAX_FILE_SIZE = 100 * 1024 * 1024;
const VERIFIER_TEXT = 'filebox-vault-v1';
const MIN_PASSWORD_LENGTH = 6;

export class Vault {
  private readonly root: string;
  private key: cryptoFramework.SymKey | undefined = undefined;
  private items: VaultItem[] = [];

  constructor(filesDir: string) {
    this.root = filesDir + '/' + VAULT_DIR;
  }

  async initialize(): Promise<void> {
    if (!(await fileIo.access(this.root))) {
      await fileIo.mkdir(this.root, true);
    }
    const stat = await fileIo.lstat(this.root);
    if (!stat.isDirectory() || stat.isSymbolicLink()) {
      throw new VaultError('加密空间目录不可用。');
    }
    await this.loadIndex();
  }

  async isConfigured(): Promise<boolean> {
    return (await fileIo.access(this.root + '/' + SALT_NAME)) &&
      (await fileIo.access(this.root + '/' + VERIFIER_NAME));
  }

  isUnlocked(): boolean {
    return this.key !== undefined;
  }

  list(): VaultItem[] {
    return this.items.slice();
  }

  /** 首次设置密码。盐随机生成并存盘，校验块用同一密钥加密一段固定文本，解锁时靠它验证密码。 */
  async setup(password: string): Promise<void> {
    this.requirePassword(password);
    if (await this.isConfigured()) {
      throw new VaultError('加密空间已设置密码，请直接解锁。');
    }
    const salt = this.random(SALT_SIZE);
    await this.write(this.root + '/' + SALT_NAME, salt.buffer as ArrayBuffer);
    const key = await this.deriveKey(password, salt);
    await this.write(this.root + '/' + VERIFIER_NAME, await this.encrypt(key, this.encode(VERIFIER_TEXT)));
    this.key = key;
  }

  async unlock(password: string): Promise<void> {
    if (!(await this.isConfigured())) {
      throw new VaultError('请先设置加密空间密码。');
    }
    const salt = new Uint8Array(await this.read(this.root + '/' + SALT_NAME));
    const key = await this.deriveKey(password, salt);
    const sealed = await this.read(this.root + '/' + VERIFIER_NAME);
    let plain: ArrayBuffer;
    try {
      plain = await this.decrypt(key, sealed);
    } catch (error) {
      throw new VaultError('密码不正确。');
    }
    if (this.decode(plain) !== VERIFIER_TEXT) {
      throw new VaultError('密码不正确。');
    }
    this.key = key;
  }

  lock(): void {
    this.key = undefined;
  }

  /** 把沙箱或授权目录中的文件加密收入。原件由调用方决定是否删除。 */
  async add(sourcePath: string, name: string): Promise<void> {
    const key = this.requireKey();
    const stat = await fileIo.lstat(sourcePath);
    if (!stat.isFile()) {
      throw new VaultError('只能加密单个文件。');
    }
    if (stat.size > MAX_FILE_SIZE) {
      throw new VaultError('文件超过 100 MB，暂不支持加密。');
    }

    const sealed = await this.encrypt(key, await this.read(sourcePath));
    const id = this.newId();
    await this.write(this.root + '/' + id + SEALED_SUFFIX, sealed);
    this.items.unshift({
      id: id,
      name: name,
      category: classify(name),
      size: stat.size,
      addedAt: Date.now()
    });
    await this.saveIndex();
  }

  async remove(id: string): Promise<void> {
    this.requireKey();
    const index = this.items.findIndex((item: VaultItem) => item.id === id);
    if (index < 0) {
      throw new VaultError('该文件已不在加密空间中。');
    }
    await fileIo.unlink(this.sealedPath(id));
    this.items.splice(index, 1);
    await this.saveIndex();
  }

  /** 解密还原到指定目录，同名时自动加序号，返回最终路径。还原即移出加密空间：明文落盘成功后才删密文，中途失败不会丢文件。 */
  async restore(id: string, directory: string): Promise<string> {
    const key = this.requireKey();
    const index = this.items.findIndex((entry: VaultItem) => entry.id === id);
    if (index < 0) {
      throw new VaultError('该文件已不在加密空间中。');
    }
    const item = this.items[index];
    const plain = await this.decrypt(key, await this.read(this.sealedPath(id)));
    const destination = await this.availablePath(directory, item.name);
    await this.write(destination, plain);
    // 明文已经写好，这里才移除密文与索引条目；顺序反过来的话写失败就两头空。
    await fileIo.unlink(this.sealedPath(id));
    this.items.splice(index, 1);
    await this.saveIndex();
    return destination;
  }

  /** 改密码要重新派生密钥，因此所有密文都必须用新密钥重封一遍，否则旧密文再也解不开。 */
  async changePassword(current: string, next: string): Promise<void> {
    this.requirePassword(next);
    const salt = new Uint8Array(await this.read(this.root + '/' + SALT_NAME));
    const oldKey = await this.deriveKey(current, salt);
    try {
      const plain = await this.decrypt(oldKey, await this.read(this.root + '/' + VERIFIER_NAME));
      if (this.decode(plain) !== VERIFIER_TEXT) {
        throw new VaultError('当前密码不正确。');
      }
    } catch (error) {
      throw new VaultError('当前密码不正确。');
    }

    const newSalt = this.random(SALT_SIZE);
    const newKey = await this.deriveKey(next, newSalt);
    for (const item of this.items) {
      const path = this.sealedPath(item.id);
      const reopened = await this.encrypt(newKey, await this.decrypt(oldKey, await this.read(path)));
      await this.write(path, reopened);
    }
    await this.write(this.root + '/' + SALT_NAME, newSalt.buffer as ArrayBuffer);
    await this.write(this.root + '/' + VERIFIER_NAME, await this.encrypt(newKey, this.encode(VERIFIER_TEXT)));
    this.key = newKey;
  }

  private sealedPath(id: string): string {
    if (!/^[a-z0-9-]+$/.test(id)) {
      throw new VaultError('加密空间条目编号无效。');
    }
    return this.root + '/' + id + SEALED_SUFFIX;
  }

  private requireKey(): cryptoFramework.SymKey {
    if (!this.key) {
      throw new VaultError('请先解锁加密空间。');
    }
    return this.key;
  }

  private requirePassword(password: string): void {
    if (password.length < MIN_PASSWORD_LENGTH) {
      throw new VaultError('密码至少需要 ' + MIN_PASSWORD_LENGTH.toString() + ' 位。');
    }
  }

  private async deriveKey(password: string, salt: Uint8Array): Promise<cryptoFramework.SymKey> {
    return this.step('派生密钥', async (): Promise<cryptoFramework.SymKey> => {
      if (apiLevel() < 11) {
        return this.deriveKeyByJs(password, salt);
      }
      // 实测结论：createKdf 的参数必须带摘要（PBKDF2|SHA256），只写 PBKDF2 会报 401 create C obj failed；
      // 而 spec.algName 只能写基础算法名 PBKDF2，写成 PBKDF2|SHA256 会报 401 build context fail。
      const spec: cryptoFramework.PBKDF2Spec = {
        algName: KDF_SPEC_NAME,
        password: password,
        salt: salt,
        iterations: ITERATIONS,
        keySize: KEY_SIZE
      };
      const secret = await cryptoFramework.createKdf(KDF_ALGORITHM).generateSecret(spec);
      return cryptoFramework.createSymKeyGenerator('AES256').convertKey(secret);
    });
  }

  /**
   * cryptoFramework.createKdf 从 API 11 才有，API 10 上改用纯 ArkTS 的 PBKDF2（见 Pbkdf2.ets）。
   * 摘要、迭代次数、输出长度都与原生 KDF 相同，所以两条路径算出的密钥一致，密文可以互相解开。
   */
  private async deriveKeyByJs(password: string, salt: Uint8Array): Promise<cryptoFramework.SymKey> {
    const passwordBytes = new Uint8Array(this.encode(password));
    const derived = await pbkdf2HmacSha256(passwordBytes, salt, ITERATIONS, KEY_SIZE);
    return cryptoFramework.createSymKeyGenerator('AES256').convertKey({ data: derived });
  }

  /** 给每个加密步骤打上名字，出错时日志能直接指出是哪一步。 */
  private async step<T>(name: string, action: () => Promise<T>): Promise<T> {
    try {
      return await action();
    } catch (error) {
      hilog.error(0x0001, 'FileBoxVault', '步骤 %{public}s 失败: %{public}s', name, describeError(error));
      // ArkTS 要求 throw 的静态类型是 Error，这里只做类型收敛，运行时原样抛出。
      throw error as Error;
    }
  }

  private async encrypt(key: cryptoFramework.SymKey, plain: ArrayBuffer): Promise<ArrayBuffer> {
    const iv = this.random(IV_SIZE);
    return this.step('加密', async (): Promise<ArrayBuffer> => {
      const cipher = cryptoFramework.createCipher('AES256|GCM|PKCS7');
      // 实测结论：ParamsSpec.algName 要写规格类名 GcmParamsSpec，写成 AES256 会在 init 阶段报 401；
      // 加密时 authTag 必须给满 16 字节（内容由 doFinal 覆盖），空数组同样会被拒绝。
      const params: cryptoFramework.GcmParamsSpec = {
        algName: GCM_SPEC_NAME,
        iv: { data: iv },
        aad: { data: new Uint8Array(0) },
        authTag: { data: new Uint8Array(TAG_SIZE) }
      };
      await cipher.init(cryptoFramework.CryptoMode.ENCRYPT_MODE, key, params);
      const body = await cipher.update({ data: new Uint8Array(plain) });
      const tag = await cipher.doFinal(null);
      if (!tag || tag.data.length < TAG_SIZE) {
        throw new VaultError('加密框架没有返回认证标签。');
      }
      return this.concat(iv, body.data, tag.data);
    });
  }

  private async decrypt(key: cryptoFramework.SymKey, sealed: ArrayBuffer): Promise<ArrayBuffer> {
    if (sealed.byteLength < IV_SIZE + TAG_SIZE) {
      throw new VaultError('加密文件已损坏。');
    }
    const all = new Uint8Array(sealed);
    const iv = all.slice(0, IV_SIZE);
    const tag = all.slice(all.length - TAG_SIZE);
    const body = all.slice(IV_SIZE, all.length - TAG_SIZE);

    return this.step('解密', async (): Promise<ArrayBuffer> => {
      const cipher = cryptoFramework.createCipher('AES256|GCM|PKCS7');
      const params: cryptoFramework.GcmParamsSpec = {
        algName: GCM_SPEC_NAME,
        iv: { data: iv },
        aad: { data: new Uint8Array(0) },
        authTag: { data: tag }
      };
      await cipher.init(cryptoFramework.CryptoMode.DECRYPT_MODE, key, params);
      // 认证标签已经在 init 的参数里交给框架，doFinal 不能再传数据：
      // 再传一次会被当成待解密的密文，标签校验必然失败（17630001）。
      // 明文由 update 与 doFinal 两段输出拼成，数据量小时 update 可能什么都不返回。
      const head = await cipher.update({ data: body });
      const tail = await cipher.doFinal(null);
      const merged = new Uint8Array(head.data.length + (tail ? tail.data.length : 0));
      merged.set(head.data, 0);
      if (tail) {
        merged.set(tail.data, head.data.length);
      }
      return merged.buffer.slice(merged.byteOffset, merged.byteOffset + merged.byteLength) as ArrayBuffer;
    });
  }

  private concat(iv: Uint8Array, body: Uint8Array, tag: Uint8Array): ArrayBuffer {
    const merged = new Uint8Array(iv.length + body.length + tag.length);
    merged.set(iv, 0);
    merged.set(body, iv.length);
    merged.set(tag, iv.length + body.length);
    return merged.buffer as ArrayBuffer;
  }

  private random(length: number): Uint8Array {
    return cryptoFramework.createRandom().generateRandomSync(length).data;
  }

  private encode(text: string): ArrayBuffer {
    const bytes = new util.TextEncoder().encodeInto(text);
    return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
  }

  private decode(buffer: ArrayBuffer): string {
    // decodeToString 从 API 12 才有，decodeWithStream 是 API 9 起就有的等价接口。
    return util.TextDecoder.create('utf-8').decodeWithStream(new Uint8Array(buffer), { stream: false });
  }

  private newId(): string {
    const random = cryptoFramework.createRandom().generateRandomSync(8).data;
    let id = Date.now().toString(36) + '-';
    for (let index = 0; index < random.length; index++) {
      id += random[index].toString(16).padStart(2, '0');
    }
    return id;
  }

  private async read(path: string): Promise<ArrayBuffer> {
    const file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
    try {
      const stat = await fileIo.stat(file.fd);
      const buffer = new ArrayBuffer(stat.size);
      const read = await fileIo.read(file.fd, buffer);
      return read === stat.size ? buffer : buffer.slice(0, read);
    } finally {
      await fileIo.close(file);
    }
  }

  private async write(path: string, data: ArrayBuffer): Promise<void> {
    const file = await fileIo.open(path,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
    try {
      await fileIo.write(file.fd, data);
    } finally {
      await fileIo.close(file);
    }
  }

  private async availablePath(directory: string, name: string): Promise<string> {
    const dot = name.lastIndexOf('.');
    const stem = dot > 0 ? name.substring(0, dot) : name;
    const extension = dot > 0 ? name.substring(dot) : '';
    for (let count = 1; count < 1000; count++) {
      const candidate = directory + '/' + (count === 1 ? name : stem + ' (' + count.toString() + ')' + extension);
      if (!(await fileIo.access(candidate))) {
        return candidate;
      }
    }
    throw new VaultError('目标目录中同名文件过多。');
  }

  private async loadIndex(): Promise<void> {
    const path = this.root + '/' + INDEX_NAME;
    if (!(await fileIo.access(path))) {
      this.items = [];
      return;
    }
    try {
      const parsed = JSON.parse(this.decode(await this.read(path))) as VaultIndex;
      const items: VaultItem[] = [];
      for (const item of parsed.items) {
        // 索引可能被外部改坏，条目字段不完整的一律丢弃，避免界面拿到半截数据。
        if (typeof item.id === 'string' && typeof item.name === 'string' && typeof item.size === 'number') {
          items.push({
            id: item.id,
            name: item.name,
            category: item.category || classify(item.name),
            size: item.size,
            addedAt: typeof item.addedAt === 'number' ? item.addedAt : 0
          });
        }
      }
      this.items = items;
    } catch (error) {
      this.items = [];
    }
  }

  private async saveIndex(): Promise<void> {
    const index: VaultIndex = { version: 1, items: this.items };
    await this.write(this.root + '/' + INDEX_NAME, this.encode(JSON.stringify(index)));
  }
}
