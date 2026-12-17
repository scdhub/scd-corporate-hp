// テスト用の正しい入力
export const validInput = () => ({
  kind: '開発・お見積りのご相談',
  org: '株式会社テスト',
  who: '山田 太郎',
  kana: 'ヤマダ タロウ',
  tel: '03-1234-5678',
  email: 'taro@example.com',
  email2: 'taro@example.com',
  message: 'お見積りをお願いします。\r\n2行目です。',
  agree: true,
});

// テスト用の正しい新卒の応募（HP は会社名と内容の欄を送らない）
export const validGraduateInput = () => ({
  kind: '新卒・第二新卒者採用',
  who: '佐藤 花子',
  kana: 'サトウ ハナコ',
  tel: '090-1234-5678',
  email: 'hanako@example.com',
  email2: 'hanako@example.com',
  school: '〇〇大学',
  faculty: '工学部',
  department: '情報工学科',
  graduation: '2027-03',
  agree: true,
});
