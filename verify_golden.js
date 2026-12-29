// 独立金标校验脚本：用 Node 复刻 LenoMusic 的网易 weapi 与酷我 DES 变体，
// 逐字节比对源项目 test/test_netease_crypto.leno 与 kuwo_des.leno 提供的金标向量。
const crypto = require('crypto');

// ==================== 网易 weapi ====================
const IV = "0102030405060708";
const KEY_ONE = "0CoJUm6Qyw8W8jud";
const KEY_TWO = "xYz9Kq2LmN8pR4sT";
const MODULUS_HEX = "e0b509f6259df8642dbc35662901477df22677ec152b5ff68ace615bb7b725152b3ab17a876aea8a5aa76d2e417629ec4ee341f56135fccf695280104e0312ecbda92557c93870114af6c9d05c4f7f0c3685b7a46bee255932575cce10b424d813cfe4875d3e82047b97ddef52741d546b8e289dc6935b3ece0462db0a22b8e7";
const PUB_EXP = 65537n;

function aesOnce(text, key) {
  const cipher = crypto.createCipheriv('aes-128-cbc', Buffer.from(key, 'utf8'), Buffer.from(IV, 'utf8'));
  const enc = Buffer.concat([cipher.update(Buffer.from(text, 'utf8')), cipher.final()]);
  return enc.toString('base64');
}
function weapiparams(json) { return aesOnce(aesOnce(json, KEY_ONE), KEY_TWO); }
function reverse(s) { return s.split('').reverse().join(''); }
function modPow(base, exp, mod) {
  let r = 1n; base %= mod;
  while (exp > 0n) { if (exp & 1n) r = (r * base) % mod; base = (base * base) % mod; exp >>= 1n; }
  return r;
}
function rsaencrypt(key) {
  const rev = reverse(key);
  const m = BigInt('0x' + Buffer.from(rev, 'utf8').toString('hex'));
  const mod = BigInt('0x' + MODULUS_HEX);
  return modPow(m, PUB_EXP, mod).toString(16).padStart(256, '0');
}
function urlsafeb64(s) {
  let out = '';
  for (const c of s) out += c === '+' ? '%2B' : c === '/' ? '%2F' : c === '=' ? '%3D' : c;
  return out;
}
function weapibody(json) { return "params=" + urlsafeb64(weapiparams(json)) + "&encSecKey=" + rsaencrypt(KEY_TWO); }

// ==================== 酷我 DES 变体 ====================
const MASK32 = (1n << 32n) - 1n;
const MASK64 = (1n << 64n) - 1n;
const SECRET_KEY_SONG = "ylzsxkwm";
const ROTLS = [1, 1, 2, 2, 2, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 1];
const ROTMASK = [0n, 0x100001n, 0x300003n];
const E = [31,0,1,2,3,4,-1,-1,3,4,5,6,7,8,-1,-1, 7,8,9,10,11,12,-1,-1,11,12,13,14,15,16,-1,-1, 15,16,17,18,19,20,-1,-1,19,20,21,22,23,24,-1,-1, 23,24,25,26,27,28,-1,-1,27,28,29,30,31,30,-1,-1];
const IP1 = [39,7,47,15,55,23,63,31,38,6,46,14,54,22,62,30, 37,5,45,13,53,21,61,29,36,4,44,12,52,20,60,28, 35,3,43,11,51,19,59,27,34,2,42,10,50,18,58,26, 33,1,41,9,49,17,57,25,32,0,40,8,48,16,56,24];
const IP2 = [57,49,41,33,25,17,9,1,59,51,43,35,27,19,11,3, 61,53,45,37,29,21,13,5,63,55,47,39,31,23,15,7, 56,48,40,32,24,16,8,0,58,50,42,34,26,18,10,2, 60,52,44,36,28,20,12,4,62,54,46,38,30,22,14,6];
const PBOX = [15,6,19,20,28,11,27,16,0,14,22,25,4,17,30,9, 1,7,23,13,31,26,2,8,18,12,29,5,21,10,3,24];
const PC1 = [56,48,40,32,24,16,8,0,57,49,41,33,25,17,9,1, 58,50,42,34,26,18,10,2,59,51,43,35,62,54,46,38, 30,22,14,6,61,53,45,37,29,21,13,5,60,52,44,36, 28,20,12,4,27,19,11,3];
const PC2 = [13,16,10,23,0,4,-1,-1,2,27,14,5,20,9,-1,-1, 22,18,11,3,25,7,-1,-1,15,6,26,19,12,1,-1,-1, 40,51,30,36,46,54,-1,-1,29,39,50,44,32,47,-1,-1, 43,48,38,55,33,52,-1,-1,45,41,49,35,28,31,-1,-1];
const SBOX = [
 [14,4,3,15,2,13,5,3,13,14,6,9,11,2,0,5,4,1,10,12,15,6,9,10,1,8,12,7,8,11,7,0,0,15,10,5,14,4,9,10,7,8,12,3,13,1,3,6,15,12,6,11,2,9,5,0,4,2,11,14,1,7,8,13],
 [15,0,9,5,6,10,12,9,8,7,2,12,3,13,5,2,1,14,7,8,11,4,0,3,14,11,13,6,4,1,10,15,3,13,12,11,15,3,6,0,4,10,1,7,8,4,11,14,13,8,0,6,2,15,9,5,7,1,10,12,14,2,5,9],
 [10,13,1,11,6,8,11,5,9,4,12,2,15,3,2,14,0,6,13,1,3,15,4,10,14,9,7,12,5,0,8,7,13,1,2,4,3,6,12,11,0,13,5,14,6,8,15,2,7,10,8,15,4,9,11,5,9,0,14,3,10,7,1,12],
 [7,10,1,15,0,12,11,5,14,9,8,3,9,7,4,8,13,6,2,1,6,11,12,2,3,0,5,14,10,13,15,4,13,3,4,9,6,10,1,12,11,0,2,5,0,13,14,2,8,15,7,4,15,1,10,7,5,6,12,11,3,8,9,14],
 [2,4,8,15,7,10,13,6,4,1,3,12,11,7,14,0,12,2,5,9,10,13,0,3,1,11,15,5,6,8,9,14,14,11,5,6,4,1,3,10,2,12,15,0,13,2,8,5,11,8,0,15,7,14,9,4,12,7,10,9,1,13,6,3],
 [12,9,0,7,9,2,14,1,10,15,3,4,6,12,5,11,1,14,13,0,2,8,7,13,15,5,4,10,8,3,11,6,10,4,6,11,7,9,0,6,4,2,13,1,9,15,3,8,15,3,1,14,12,5,11,0,2,12,14,7,5,10,8,13],
 [4,1,3,10,15,12,5,0,2,11,9,6,8,7,6,9,11,4,12,15,0,3,10,5,14,13,7,8,13,14,1,2,13,6,14,9,4,1,2,14,11,13,5,0,1,10,8,3,0,11,3,5,9,4,15,2,7,8,12,15,10,7,6,12],
 [13,7,10,0,6,9,5,15,8,4,3,10,11,14,12,5,2,11,9,6,15,12,0,3,4,1,14,13,1,2,7,8,1,2,12,15,10,4,0,3,13,14,6,9,7,8,9,6,15,1,5,12,3,10,14,5,8,7,11,0,4,13,2,11]
];
function shuffle(table, bits, value) {
  let out = 0n;
  for (let p = 0; p < bits; p++) {
    const src = table[p];
    if (src >= 0 && ((value >> BigInt(src)) & 1n) !== 0n) out |= (1n << BigInt(p));
  }
  return out & MASK64;
}
function makesubkeys(keyint, mode) {
  let keys = [];
  let cv = shuffle(PC1, 56, keyint);
  for (let i = 0; i < 16; i++) {
    const amt = ROTLS[i]; const mask = ROTMASK[amt];
    cv = (((cv & mask) << BigInt(28 - amt)) | ((cv & (MASK64 - mask)) >> BigInt(amt))) & MASK64;
    keys.push(shuffle(PC2, 64, cv));
  }
  if (mode === 1) keys = keys.slice().reverse();
  return keys;
}
function des64(keys, block) {
  const permuted = shuffle(IP2, 64, block);
  let halves = [permuted & MASK32, (permuted >> 32n) & MASK32];
  for (let i = 0; i < 16; i++) {
    const mixed = shuffle(E, 64, halves[1]) ^ keys[i];
    let bits = 0n;
    for (let b = 7; b >= 0; b--) {
      const idx = Number((mixed >> BigInt(b * 8)) & 0xFFn);
      bits = (bits << 4n) | (BigInt(SBOX[b][idx]) & 15n);
    }
    halves = [halves[1], (halves[0] ^ shuffle(PBOX, 32, bits)) & MASK32];
  }
  const pre = ((halves[0] & MASK32) << 32n) | (halves[1] & MASK32);
  return shuffle(IP1, 64, pre) & MASK64;
}
function keyfromstring(key) {
  const bs = Buffer.from(key, 'utf8');
  let value = 0n;
  const n = Math.min(8, bs.length);
  for (let i = 0; i < n; i++) value |= BigInt(bs[i]) << BigInt(i * 8);
  return value & MASK64;
}
function appendbytes(out, value) {
  for (let k = 0; k < 8; k++) out.push(Number((value >> BigInt(k * 8)) & 0xFFn));
}
function cryptbytes(msg, mode) {
  const keys = makesubkeys(keyfromstring(SECRET_KEY_SONG), mode);
  const out = [];
  const total = msg.length;
  const fullblocks = Math.floor(total / 8);
  for (let m = 0; m < fullblocks; m++) {
    let block = 0n;
    for (let i = 0; i < 8; i++) block |= BigInt(msg[m * 8 + i] & 0xFF) << BigInt(i * 8);
    appendbytes(out, des64(keys, block & MASK64));
  }
  if ((total % 8) !== 0 || mode === 0) {
    let tail = 0n;
    for (let i = 0; i < (total % 8); i++) tail |= BigInt(msg[fullblocks * 8 + i] & 0xFF) << BigInt(i * 8);
    appendbytes(out, des64(keys, tail & MASK64));
  }
  return out;
}
function encryptquery(query) {
  return Buffer.from(cryptbytes(Array.from(Buffer.from(query, 'utf8')), 0)).toString('base64');
}

// ==================== 断言并输出 ====================
let pass = 0, fail = 0;
function eq(name, got, want) {
  if (got === want) { pass++; console.log('  PASS  ' + name); }
  else { fail++; console.log('  FAIL  ' + name + '\n        got  = ' + got + '\n        want = ' + want); }
}
console.log('=== 网易 weapi 金标 ===');
const PLAIN = '{"a":1}';
eq('单轮 AES', aesOnce(PLAIN, KEY_ONE), 'U7nqija8yGUt9t6SPGXNjQ==');
eq('两轮 AES = params', weapiparams(PLAIN), 'YAwRl+G2bY1p+OPVaNP5X8s9Uhpi3XTuYj7MQLpJqic=');
eq('encSecKey', rsaencrypt(KEY_TWO), '140045a002b91307e676d6ffa2aeb6db1ebf4fb93efbb4b5bcb4130cbbf58f0492d8beae356e0797f638618aff2b6874c4cc55ccc3c150c63d7acb1f3219533599ff220fe2c0c8d2e0fc04e3d8b0a1734028169acee3d66f14eb41453b746236c6ed368f7de91ab749474d540f5744497849353f7dc2c05d4461fdb9b5de86d2');
eq('weapibody', weapibody(PLAIN), 'params=YAwRl%2BG2bY1p%2BOPVaNP5X8s9Uhpi3XTuYj7MQLpJqic%3D&encSecKey=140045a002b91307e676d6ffa2aeb6db1ebf4fb93efbb4b5bcb4130cbbf58f0492d8beae356e0797f638618aff2b6874c4cc55ccc3c150c63d7acb1f3219533599ff220fe2c0c8d2e0fc04e3d8b0a1734028169acee3d66f14eb41453b746236c6ed368f7de91ab749474d540f5744497849353f7dc2c05d4461fdb9b5de86d2');

console.log('=== 酷我 DES 变体金标 ===');
eq('A', encryptquery('A'), 'lRB6F4cFq24=');
eq('ABCDEFG', encryptquery('ABCDEFG'), 'c728gu5BkTk=');
eq('ABCDEFGH', encryptquery('ABCDEFGH'), 'oPA67H8m9vRqY0iIU+Qd0Q==');
eq('ABCDEFGHI', encryptquery('ABCDEFGHI'), 'oPA67H8m9vSBuxSWuOFBNQ==');
eq('0123456789abcdef', encryptquery('0123456789abcdef'), 'dH2+2xud1kpIPHpNmEyB+2pjSIhT5B3R');

console.log('\n通过 ' + pass + ' 项，失败 ' + fail + ' 项');
process.exit(fail === 0 ? 0 : 1);