import { CryptoUtil } from './CryptoUtil';

/**
 * 网易云 weapi 参数加密 —— 忠实迁移自源项目 netease_crypto.leno。
 *
 * 算法：明文 JSON → base64(AES128CBC(json, KEY_ONE)) → base64(AES128CBC(①, KEY_TWO)) = params
 *       KEY_TWO 经「字符串反转 → 当大整数 → RSA(exp=65537)」→ 256 hex = encSecKey
 * AES 固定 IV "0102030405060708"，PKCS7 由 CryptoUtil（cryptoFramework）内部完成。
 *
 * 金标（json = {"a":1}，来自源项目 test/test_netease_crypto.leno）：
 *   单轮 = U7nqija8yGUt9t6SPGXNjQ==
 *   params = YAwRl+G2bY1p+OPVaNP5X8s9Uhpi3XTuYj7MQLpJqic=
 *   encSecKey = 140045a002b91307...（256）
 */
const IV: string = '0102030405060708';
const KEY_ONE: string = '0CoJUm6Qyw8W8jud';
const KEY_TWO: string = 'xYz9Kq2LmN8pR4sT';
const PUB_EXP: bigint = 65537n;
const MODULUS_HEX: string =
  'e0b509f6259df8642dbc35662901477df22677ec152b5ff68ace615bb7b725152b3ab17a876aea8a5aa76d2e417629ec4ee341f56135fccf695280104e0312ecbda92557c93870114af6c9d05c4f7f0c3685b7a46bee255932575cce10b424d813cfe4875d3e82047b97ddef52741d546b8e289dc6935b3ece0462db0a22b8e7';

export class NeteaseCrypto {
  static reverse(s: string): string {
    let out: string = '';
    for (let i = s.length - 1; i >= 0; i--) {
      out += s.charAt(i);
    }
    return out;
  }

  /** 一轮 AES-128-CBC + base64 */
  static async aesOnce(text: string, key: string): Promise<string> {
    const ct: Uint8Array = await CryptoUtil.aesCbcEncrypt(
      CryptoUtil.encodeUtf8(text), CryptoUtil.encodeUtf8(key), CryptoUtil.encodeUtf8(IV));
    return CryptoUtil.base64Encode(ct);
  }

  /** 明文 JSON → params（两轮 AES） */
  static async weapiparams(json: string): Promise<string> {
    const once: string = await NeteaseCrypto.aesOnce(json, KEY_ONE);
    return await NeteaseCrypto.aesOnce(once, KEY_TWO);
  }

  /** 密钥 → encSecKey（字符串反转 → 大整数 → RSA 模幂 → 左补零到 256） */
  static rsaencrypt(key: string): string {
    const rev: string = NeteaseCrypto.reverse(key);
    const m: bigint = CryptoUtil.hexToBigInt(CryptoUtil.bytesToHex(CryptoUtil.encodeUtf8(rev)));
    const mod: bigint = CryptoUtil.hexToBigInt(MODULUS_HEX);
    const c: bigint = CryptoUtil.modPow(m, PUB_EXP, mod);
    let hex: string = CryptoUtil.bigIntToHex(c);
    while (hex.length < 256) {
      hex = '0' + hex;
    }
    return hex;
  }

  /** form 体里 base64 必须转义：'+'→%2B、'/'→%2F、'='→%3D */
  static urlsafeb64(s: string): string {
    let out: string = '';
    for (let i = 0; i < s.length; i++) {
      const c: string = s.charAt(i);
      if (c === '+') {
        out += '%2B';
      } else if (c === '/') {
        out += '%2F';
      } else if (c === '=') {
        out += '%3D';
      } else {
        out += c;
      }
    }
    return out;
  }

  /** 明文 JSON → POST form 体 */
  static async weapibody(json: string): Promise<string> {
    const params: string = await NeteaseCrypto.weapiparams(json);
    return 'params=' + NeteaseCrypto.urlsafeb64(params) + '&encSecKey=' + NeteaseCrypto.rsaencrypt(KEY_TWO);
  }

  /** 自测用 */
  static secretkey(): string {
    return KEY_TWO;
  }
}