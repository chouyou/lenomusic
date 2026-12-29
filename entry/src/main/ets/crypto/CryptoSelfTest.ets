import { NeteaseCrypto } from './NeteaseCrypto';
import { KuwoDes } from './KuwoDes';
import { Logger } from '../common/Logger';
import { AppConstants } from '../common/Constants';

interface SelfTestItem {
  name: string;
  got: string;
  want: string;
}

/**
 * 加密金标自测 —— 金标全部来自源项目 test/test_netease_crypto.leno 与 kuwo_des.leno。
 * 在设备/模拟器上调用 CryptoSelfTest.run() 即可逐字节校验 AES / RSA / 酷我 DES 变体。
 * （本机无设备时，可用工程根 verify_golden.js 以 Node.js 复现同一套金标。）
 */
export class CryptoSelfTest {
  private static item(name: string, got: string, want: string): SelfTestItem {
    return { name: name, got: got, want: want };
  }

  static async run(): Promise<string> {
    const items: SelfTestItem[] = [];

    // 网易 weapi（json = {"a":1}）
    items.push(CryptoSelfTest.item('netease.aes1',
      await NeteaseCrypto.aesOnce('{"a":1}', '0CoJUm6Qyw8W8jud'), 'U7nqija8yGUt9t6SPGXNjQ=='));
    items.push(CryptoSelfTest.item('netease.params',
      await NeteaseCrypto.weapiparams('{"a":1}'), 'YAwRl+G2bY1p+OPVaNP5X8s9Uhpi3XTuYj7MQLpJqic='));
    items.push(CryptoSelfTest.item('netease.encSecKey',
      NeteaseCrypto.rsaencrypt(NeteaseCrypto.secretkey()),
      '140045a002b91307e676d6ffa2aeb6db1ebf4fb93efbb4b5bcb4130cbbf58f0492d8beae356e0797f638618aff2b6874c4cc55ccc3c150c63d7acb1f3219533599ff220fe2c0c8d2e0fc04e3d8b0a1734028169acee3d66f14eb41453b746236c6ed368f7de91ab749474d540f5744497849353f7dc2c05d4461fdb9b5de86d2'));
    items.push(CryptoSelfTest.item('netease.reverse', NeteaseCrypto.reverse('abc'), 'cba'));

    // 酷我 DES 变体
    items.push(CryptoSelfTest.item('kuwo.A', KuwoDes.encryptquery('A'), 'lRB6F4cFq24='));
    items.push(CryptoSelfTest.item('kuwo.ABCDEFG', KuwoDes.encryptquery('ABCDEFG'), 'c728gu5BkTk='));
    items.push(CryptoSelfTest.item('kuwo.ABCDEFGH', KuwoDes.encryptquery('ABCDEFGH'), 'oPA67H8m9vRqY0iIU+Qd0Q=='));
    items.push(CryptoSelfTest.item('kuwo.ABCDEFGHI', KuwoDes.encryptquery('ABCDEFGHI'), 'oPA67H8m9vSBuxSWuOFBNQ=='));
    items.push(CryptoSelfTest.item('kuwo.0123456789abcdef', KuwoDes.encryptquery('0123456789abcdef'),
      'dH2+2xud1kpIPHpNmEyB+2pjSIhT5B3R'));

    let pass: number = 0;
    let fail: number = 0;
    const lines: string[] = [];
    for (let i = 0; i < items.length; i++) {
      const it: SelfTestItem = items[i];
      if (it.got === it.want) {
        pass++;
        lines.push('  PASS  ' + it.name);
      } else {
        fail++;
        lines.push('  FAIL  ' + it.name + '\n        got  = ' + it.got + '\n        want = ' + it.want);
      }
    }
    lines.push('=== ' + pass + ' pass, ' + fail + ' fail ===');
    const report: string = lines.join('\n');
    Logger.info(AppConstants.TAG, 'CryptoSelfTest\n' + report);
    return report;
  }
}