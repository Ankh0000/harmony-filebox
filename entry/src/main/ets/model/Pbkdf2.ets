/**
 * 纯 ArkTS 实现的 PBKDF2-HMAC-SHA256（输出不超过 32 字节，即单个 SHA-256 分组）。
 *
 * 工程的兼容版本是 OpenHarmony 4.0（API 10），而 cryptoFramework.createKdf 从 API 11 才有，
 * Mac 的同步接口（initSync/updateSync/doFinalSync）从 API 12 才有。API 10 上只剩异步 Mac 接口，
 * 10 万轮迭代要跨线程池调用 30 万次，在 QEMU 虚拟机上实测要一分多钟，没法用。
 *
 * 把 SHA-256 整个搬进 ArkTS 之后没有任何系统接口依赖，10 万轮大约 1 秒，
 * 结果与原生 KDF 逐字节相同——应用内用「低版本路径建库、原生路径解锁」交叉验证过。
 */

const ROUND_CONSTANTS: number[] = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2
];

function rotr(value: number, bits: number): number {
  return (value >>> bits) | (value << (32 - bits));
}

/** 计算 message 前 length 字节的 SHA-256 摘要。 */
function sha256(message: Uint8Array, length: number): Uint8Array {
  // 填充到 64 字节的整数倍：消息 + 0x80 + 若干 0 + 8 字节大端比特长度。
  const padded = (((length + 9 + 63) >> 6) << 6);
  const data = new Uint8Array(padded);
  data.set(message.subarray(0, length), 0);
  data[length] = 0x80;
  const view = new DataView(data.buffer);
  const bits = length * 8;
  view.setUint32(padded - 8, Math.floor(bits / 0x100000000), false);
  view.setUint32(padded - 4, bits >>> 0, false);

  const h = new Uint32Array(8);
  h[0] = 0x6a09e667;
  h[1] = 0xbb67ae85;
  h[2] = 0x3c6ef372;
  h[3] = 0xa54ff53a;
  h[4] = 0x510e527f;
  h[5] = 0x9b05688c;
  h[6] = 0x1f83d9ab;
  h[7] = 0x5be0cd19;

  const w = new Uint32Array(64);
  for (let offset = 0; offset < padded; offset += 64) {
    for (let i = 0; i < 16; i++) {
      w[i] = view.getUint32(offset + i * 4, false);
    }
    for (let i = 16; i < 64; i++) {
      const x = w[i - 15];
      const y = w[i - 2];
      const s0 = rotr(x, 7) ^ rotr(x, 18) ^ (x >>> 3);
      const s1 = rotr(y, 17) ^ rotr(y, 19) ^ (y >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) | 0;
    }

    let a = h[0];
    let b = h[1];
    let c = h[2];
    let d = h[3];
    let e = h[4];
    let f = h[5];
    let g = h[6];
    let last = h[7];
    for (let i = 0; i < 64; i++) {
      const s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      const choice = (e & f) ^ (~e & g);
      const t1 = (last + s1 + choice + ROUND_CONSTANTS[i] + w[i]) | 0;
      const s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      const majority = (a & b) ^ (a & c) ^ (b & c);
      const t2 = (s0 + majority) | 0;
      last = g;
      g = f;
      f = e;
      e = (d + t1) | 0;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) | 0;
    }
    h[0] = (h[0] + a) | 0;
    h[1] = (h[1] + b) | 0;
    h[2] = (h[2] + c) | 0;
    h[3] = (h[3] + d) | 0;
    h[4] = (h[4] + e) | 0;
    h[5] = (h[5] + f) | 0;
    h[6] = (h[6] + g) | 0;
    h[7] = (h[7] + last) | 0;
  }

  const digest = new Uint8Array(32);
  const out = new DataView(digest.buffer);
  for (let i = 0; i < 8; i++) {
    out.setUint32(i * 4, h[i], false);
  }
  return digest;
}

/**
 * PBKDF2-HMAC-SHA256：password、salt 为原始字节，size 不超过 32。
 * 每 4000 轮让出一次主线程，派生期间界面仍可响应。
 */
export async function pbkdf2HmacSha256(password: Uint8Array, salt: Uint8Array, iterations: number,
  size: number): Promise<Uint8Array> {
  // HMAC 的密钥块：超过 64 字节先取摘要，不足补 0。
  const keyBlock = new Uint8Array(64);
  if (password.length > 64) {
    keyBlock.set(sha256(password, password.length), 0);
  } else {
    keyBlock.set(password, 0);
  }
  // inner = (K⊕ipad)‖消息，outer = (K⊕opad)‖内层摘要。两块缓冲区全程复用，避免每轮都分配内存。
  const inner = new Uint8Array(64 + Math.max(32, salt.length + 4));
  const outer = new Uint8Array(96);
  for (let i = 0; i < 64; i++) {
    inner[i] = keyBlock[i] ^ 0x36;
    outer[i] = keyBlock[i] ^ 0x5c;
  }

  // U1 = HMAC(password, salt‖INT(1))，之后每轮以上一轮的输出作为消息。
  const first = new Uint8Array(salt.length + 4);
  first.set(salt, 0);
  first[salt.length + 3] = 1;
  inner.set(first, 64);
  outer.set(sha256(inner, 64 + first.length), 64);
  let block = sha256(outer, 96);

  const derived = new Uint8Array(size);
  derived.set(block.subarray(0, size), 0);
  for (let round = 1; round < iterations; round++) {
    inner.set(block, 64);
    outer.set(sha256(inner, 96), 64);
    block = sha256(outer, 96);
    for (let i = 0; i < size; i++) {
      derived[i] ^= block[i];
    }
    if (round % 4000 === 0) {
      await new Promise<void>((resolve) => {
        setTimeout(() => {
          resolve();
        }, 0);
      });
    }
  }
  return derived;
}
