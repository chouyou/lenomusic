import { CryptoUtil } from './CryptoUtil';

/**
 * QQ 音乐加密原语 —— 迁移自源项目 qq_crypto.leno 的加密部分（设备指纹注册流程留待网络层）。
 *
 * 原语：
 *   - AES-128-CBC，IV 就是 key（上游 modes.CBC(key)），PKCS7
 *   - RSA PKCS#1 v1.5（1024 位，e=65537），随机非零填充
 *   - MD5 签名 / 设备指纹
 *
 * 注意：RSA PKCS#1 含随机填充，无法像网易那样做固定金标；此处保证结构与源实现一致。
 *       源项目注释记录该注册接口当前返回“鉴权失败”，实际使用回落 FALLBACK_Q36。
 */
const MODULUS_HEX: string =
  'c4231830a2eb5fc2827170641e79d80fec51bda9a22e4b4ab37d1f205a4ae44d928cda25879f66a3429051663312a127faf8a246bdaaf63918417e90d7c95b5908aa6a2d0f852e4a6770294a548ac1c2fe8f1f252fb826f4ac86ab9a00e7ce47d002a56e7c4b51eb889acc60ca6adbc9f72e81f4d31b1dd7464805264530ab1d';
const PUB_EXP: bigint = 65537n;

/** 上游注册失败时的兜底 QIMEI36（公开值） */
export const FALLBACK_Q36: string = '6c9d3cd110abca9b16311cee10001e717614';

export class QQCrypto {
  /** AES-128-CBC + base64，IV = key */
  static async aesb64(text: string, key: string): Promise<string> {
    const ct: Uint8Array = await CryptoUtil.aesCbcEncrypt(
      CryptoUtil.encodeUtf8(text), CryptoUtil.encodeUtf8(key), CryptoUtil.encodeUtf8(key));
    return CryptoUtil.base64Encode(ct);
  }

  /** 非零随机填充字节 1..255 */
  static randNonZeroByte(): number {
    return 1 + Math.floor(Math.random() * 255);
  }

  /**
   * RSA PKCS#1 v1.5：EM = 00 || 02 || PS(非零, ≥8) || 00 || M，整块 128 字节。
   * 返回左补零到 256 的十六进制密文。
   */
  static rsaPkcs1(msg: string): string {
    const m: Uint8Array = CryptoUtil.encodeUtf8(msg);
    const pslen: number = 128 - 3 - m.length;
    if (pslen < 8) {
      return '';
    }
    const em: number[] = [];
    em.push(0);
    em.push(2);
    for (let i = 0; i < pslen; i++) {
      em.push(QQCrypto.randNonZeroByte());
    }
    em.push(0);
    for (let i = 0; i < m.length; i++) {
      em.push(m[i] & 0xFF);
    }
    const v: bigint = CryptoUtil.hexToBigInt(CryptoUtil.bytesToHex(new Uint8Array(em)));
    const mod: bigint = CryptoUtil.hexToBigInt(MODULUS_HEX);
    let hex: string = CryptoUtil.bigIntToHex(CryptoUtil.modPow(v, PUB_EXP, mod));
    while (hex.length < 256) {
      hex = '0' + hex;
    }
    return hex;
  }

  /** MD5 十六进制签名 */
  static async md5Hex(s: string): Promise<string> {
    return CryptoUtil.md5Hex(CryptoUtil.encodeUtf8(s));
  }
}