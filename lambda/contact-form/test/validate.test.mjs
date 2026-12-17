import { test } from 'node:test';
import assert from 'node:assert/strict';
import { validate, KINDS, GRADUATE_KIND } from '../validate.mjs';
import { validInput, validGraduateInput } from './fixtures.mjs';

test('正しい入力は通り、確認用メールアドレスは結果に含めない', () => {
  const r = validate(validInput());
  assert.equal(r.ok, true);
  assert.equal(r.value.email2, undefined);
  assert.equal(r.value.message, 'お見積りをお願いします。\n2行目です。');
});

test('会社名は任意', () => {
  const input = validInput();
  delete input.org;
  const r = validate(input);
  assert.equal(r.ok, true);
  assert.equal(r.value.org, '');
});

test('種類は6つの選択肢のどれかでなければならない', () => {
  assert.deepEqual(KINDS, ['開発・お見積りのご相談', '製品・サービスについて', '新卒・第二新卒者採用', '求人・採用', 'パートナー募集', 'その他']);
  for (const kind of KINDS.filter((k) => k !== GRADUATE_KIND)) assert.equal(validate({ ...validInput(), kind }).ok, true);
  assert.equal(validate(validGraduateInput()).ok, true);
  const r = validate({ ...validInput(), kind: 'スパム' });
  assert.equal(r.ok, false);
  assert.ok(r.errors.kind);
});

test('必須項目が空なら、項目ごとにエラーを返す', () => {
  const r = validate({});
  assert.equal(r.ok, false);
  assert.deepEqual(Object.keys(r.errors).sort(), ['agree', 'email', 'email2', 'kana', 'kind', 'message', 'tel', 'who']);
});

test('文字数の上限', () => {
  assert.ok(validate({ ...validInput(), org: 'あ'.repeat(101) }).errors.org);
  assert.equal(validate({ ...validInput(), org: 'あ'.repeat(100) }).ok, true);
  assert.ok(validate({ ...validInput(), who: 'あ'.repeat(51) }).errors.who);
  assert.ok(validate({ ...validInput(), message: 'あ'.repeat(2001) }).errors.message);
  assert.equal(validate({ ...validInput(), message: 'あ'.repeat(2000) }).ok, true);
});

test('種類から外した OmniLogeX は受け付けない（2026-12-17 に削除）', () => {
  assert.ok(validate({ ...validInput(), kind: 'OmniLogeX' }).errors.kind);
});

test('フリガナはカタカナのみ', () => {
  assert.ok(validate({ ...validInput(), kana: 'やまだ' }).errors.kana);
  assert.equal(validate({ ...validInput(), kana: 'ヤマダ　タロウ' }).ok, true);
});

test('電話番号は10〜11桁、ハイフンは任意', () => {
  assert.equal(validate({ ...validInput(), tel: '09012345678' }).ok, true);
  assert.equal(validate({ ...validInput(), tel: '090-1234-5678' }).ok, true);
  assert.ok(validate({ ...validInput(), tel: '123456789' }).errors.tel);
  assert.ok(validate({ ...validInput(), tel: '０３１２３４５６７８' }).errors.tel);
});

test('電話番号はハイフンを含めて13文字まで', () => {
  assert.equal(validate({ ...validInput(), tel: '090-1234-5678' }).ok, true);
  assert.ok(validate({ ...validInput(), tel: '090--1234-5678' }).errors.tel);
  assert.ok(validate({ ...validInput(), tel: '0' + '-'.repeat(20000) + '9012345678' }).errors.tel);
});

test('フリガナとメールアドレスの文字数の上限', () => {
  assert.ok(validate({ ...validInput(), kana: 'ア'.repeat(51) }).errors.kana);
  assert.equal(validate({ ...validInput(), kana: 'ア'.repeat(50) }).ok, true);
  const long = 'a'.repeat(243) + '@example.com'; // 255 文字
  assert.equal(validate({ ...validInput(), email: long, email2: long }).errors.email, 'メールアドレスが長すぎます');
});

test('メールアドレスの形式と一致', () => {
  assert.ok(validate({ ...validInput(), email: 'taro', email2: 'taro' }).errors.email);
  assert.ok(validate({ ...validInput(), email: 'たろう@example.com', email2: 'たろう@example.com' }).errors.email);
  assert.ok(validate({ ...validInput(), email2: 'other@example.com' }).errors.email2);
});

test('改行を含むメールアドレスは通さない（メールのヘッダーへの差し込み対策）', () => {
  const evil = 'taro@example.com\r\nBcc: victim@example.com';
  const r = validate({ ...validInput(), email: evil, email2: evil });
  assert.equal(r.ok, false);
  assert.ok(r.errors.email);
});

test('内容欄以外の改行は空白に置き換える', () => {
  const r = validate({ ...validInput(), who: '山田\n太郎' });
  assert.equal(r.ok, true);
  assert.equal(r.value.who, '山田 太郎');
});

test('文字列以外の値はエラー', () => {
  const r = validate({ ...validInput(), who: { a: 1 } });
  assert.equal(r.ok, false);
  assert.ok(r.errors.who);
});

test('新卒: 学校名・学部・学科・卒業年月は必須で、会社名と内容は要らない', () => {
  const r = validate(validGraduateInput());
  assert.equal(r.ok, true);
  assert.equal(r.value.school, '〇〇大学');
  assert.equal(r.value.graduation, '2027-03');
  assert.equal('org' in r.value, false);
  assert.equal('message' in r.value, false);

  const empty = validate({ ...validGraduateInput(), school: '', faculty: '', department: '', graduation: '' });
  assert.deepEqual(Object.keys(empty.errors).sort(), ['department', 'faculty', 'graduation', 'school']);
  assert.equal(empty.errors.school, '学校名を入力してください');
});

test('新卒: 会社名や内容が送られてきても使わない', () => {
  const r = validate({ ...validGraduateInput(), org: 'あ'.repeat(500), message: 'あ'.repeat(5000) });
  assert.equal(r.ok, true);
  assert.equal('org' in r.value, false);
  assert.equal('message' in r.value, false);
});

test('新卒以外: 学校の欄が送られてきても使わない', () => {
  const r = validate({ ...validInput(), school: 'あ'.repeat(500), graduation: 'でたらめ' });
  assert.equal(r.ok, true);
  assert.equal('school' in r.value, false);
  assert.equal('graduation' in r.value, false);
});

test('新卒: 学校名・学部・学科は100文字まで', () => {
  for (const name of ['school', 'faculty', 'department']) {
    assert.ok(validate({ ...validGraduateInput(), [name]: 'あ'.repeat(101) }).errors[name], name);
    assert.equal(validate({ ...validGraduateInput(), [name]: 'あ'.repeat(100) }).ok, true, name);
  }
});

test('新卒: 卒業年月は 2027-03 の形（HP の年月の欄の値）にそろえる', () => {
  assert.equal(validate({ ...validGraduateInput(), graduation: '2025-12' }).value.graduation, '2025-12');
  // 年月の部品がないブラウザ（Firefox など）では文字で打ち込まれる
  for (const typed of ['2027年3月', '2027年03月', '2027/3', '2027/03', '2027.3', '2027-3', '202703', '２０２７年３月', '2027 年 3 月']) {
    const r = validate({ ...validGraduateInput(), graduation: typed });
    assert.equal(r.ok, true, typed);
    assert.equal(r.value.graduation, '2027-03', typed);
  }
});

test('新卒: 読めない卒業年月はエラー', () => {
  for (const bad of ['2027-13', '2027-00', '20273', '令和9年3月', '1899-03', '27年3月', '2027年', '3月']) {
    assert.equal(
      validate({ ...validGraduateInput(), graduation: bad }).errors?.graduation,
      '卒業年月・卒業見込み年月は「2027年3月」のように入力してください',
      bad,
    );
  }
});

test('同意は true のときだけ通す', () => {
  assert.ok(validate({ ...validInput(), agree: 'true' }).errors.agree);
  assert.ok(validate({ ...validInput(), agree: false }).errors.agree);
});
