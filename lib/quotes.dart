// 名言通知で届けるメッセージ（このアプリ用に書き下ろした独自の文章）

const List<String> kQuotesJa = [
  '今日の一歩は、昨日の自分への小さな勝利。',
  '時間は使い方しだいで、長くも短くもなる。',
  'まず5分だけ始めてみよう。続きはそのあとで考えればいい。',
  '完璧な計画より、動き出した不完全な計画。',
  '休むことも、予定のひとつ。',
  '小さな積み重ねは、ある日まとめて形になる。',
  '今日できたことを、ひとつ数えてから眠ろう。',
  '迷ったら、いちばん簡単なことから手をつける。',
  '時間を味方にする人は、自分の一日をよく知っている。',
  '昨日より少しだけ丁寧に過ごしてみる。',
  '大事なことほど、朝の早い時間に。',
  'やらないことを決めると、やることが輝き出す。',
  '思い通りにいかない日も、記録すれば次の手がかりになる。',
  '集中は短く、深く。休憩はしっかり。',
  '一日は24時間。誰にでも同じだけある、最高の資源。',
  '続けるコツは、やめない日を一日増やすこと。',
  '予定どおりでなくても大丈夫。戻る場所があれば。',
  '目標は遠くに、計画は今日に。',
  '終わったことを数えると、明日の自信になる。',
  '自分との約束を守れた日は、それだけで良い日。',
];

const List<String> kQuotesEn = [
  "Today's small step is a quiet win over yesterday.",
  'Time stretches or shrinks depending on how you use it.',
  'Start with just five minutes. Decide the rest later.',
  'An imperfect plan in motion beats a perfect plan on paper.',
  'Rest is part of the schedule, too.',
  'Small efforts add up and one day take shape all at once.',
  'Before you sleep, count one thing you got done today.',
  'When in doubt, begin with the easiest task.',
  'People who befriend time know their day well.',
  'Try spending today a little more carefully than yesterday.',
  'Put the important things early in the day.',
  'Deciding what not to do makes what you do shine.',
  'Even a day that went wrong becomes a clue once you record it.',
  'Focus short and deep. Rest fully.',
  'Twenty-four hours: the one resource everyone gets equally.',
  'The secret to keeping going is adding one more day you did not quit.',
  "It's fine to drift off plan, as long as you have a place to return to.",
  'Set goals far away; make plans for today.',
  'Counting what you finished builds confidence for tomorrow.',
  'A day you kept a promise to yourself is a good day.',
];

List<String> quotesFor(String languageCode) => languageCode == 'ja' ? kQuotesJa : kQuotesEn;
