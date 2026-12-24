import 'package:flutter_test/flutter_test.dart';
import 'package:leavesync/core/utils/memo_text.dart';

void main() {
  test('서식이 있는 메모는 태그 없이 줄바꿈과 목록을 살린다', () {
    expect(
      memoToPlainText('<p><b>1차 면접</b>&nbsp;안내</p><p>준비물<br>신분증</p><ul><li>이력서</li><li>포트폴리오</li></ul>'),
      '1차 면접 안내\n준비물\n신분증\n• 이력서\n• 포트폴리오',
    );
    expect(memoToPlainText('앞줄<div>뒷줄</div>'), '앞줄\n뒷줄');
  });

  test('링크 주소를 잃지 않는다', () {
    expect(memoToPlainText('<a href="https://a.kr/?x=1&amp;y=2" target="_blank">지도</a>'), '지도 (https://a.kr/?x=1&y=2)');
    expect(memoToPlainText('<a href="https://a.kr"><u>https://a.kr</u></a>'), 'https://a.kr');
  });

  test('일반 메모는 그대로 둔다', () {
    const memo = '3 < 5, 7 > 2\n<회사명> 방문\n\nR&D 센터';
    expect(memoToPlainText(memo), memo);
    expect(memoToPlainText('&lt;b&gt; &amp;lt;'), '<b> &lt;');
  });

  test('태그뿐인 메모는 빈 글이다', () => expect(memoToPlainText('<p><br></p>'), ''));
}
