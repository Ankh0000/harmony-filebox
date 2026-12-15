import { deviceInfo } from '@kit.BasicServicesKit';

/**
 * 设备 API 版本。工程的兼容版本是 OpenHarmony 4.0（API 10），所以凡是 API 11 起才有的接口，
 * 都要先问这里再决定走哪条分支。
 *
 * sdkApiVersion 按文档是纯 API 号（9、10、11……）。个别系统上报完整版本号（≥100），
 * 这里按未知处理（返回 0），让调用方走低版本分支：多画一套图标、多走一个旧接口只是外观和路径不同，
 * 在低版本设备上调用不存在的接口则是直接崩溃。
 */
export function apiLevel(): number {
  const raw = deviceInfo.sdkApiVersion;
  return raw < 100 ? raw : 0;
}
