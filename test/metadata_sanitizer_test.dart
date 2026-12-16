import 'package:flutter_test/flutter_test.dart';
import 'package:podpine/core/metadata_sanitizer.dart';

void main() {
  test('sanitizes untrusted metadata before rendering', () {
    expect(
      MetadataSanitizer.plainText(
        '<script>alert(1)</script><p>Hello &amp; welcome<br>Second line</p>',
      ),
      'Hello & welcome\nSecond line',
    );
  });

  test('allows only credential-free HTTP links', () {
    expect(
      MetadataSanitizer.safeHttpUri('https://example.test/show')?.host,
      'example.test',
    );
    expect(MetadataSanitizer.safeHttpUri('javascript:alert(1)'), isNull);
    expect(
      MetadataSanitizer.safeHttpUri('https://user:pass@example.test'),
      isNull,
    );
    expect(MetadataSanitizer.safeHttpUri('file:///private/data'), isNull);
  });

  test('preserves safe anchor destinations for linkified show notes', () {
    expect(
      MetadataSanitizer.plainText(
        '<p>Read the <a href="https://example.test/transcript">transcript</a>.</p>',
      ),
      'Read the transcript (https://example.test/transcript).',
    );
    expect(
      MetadataSanitizer.plainText(
        '<a href="javascript:alert(1)">unsafe destination</a>',
      ),
      'unsafe destination',
    );
  });

  test('entities decode once, including common named ones', () {
    expect(
      MetadataSanitizer.plainText(
        'It&rsquo;s &ldquo;live&rdquo; &mdash; caf&eacute; &amp;lt;b&amp;gt; &#8230; &#x2014; &unknown;',
      ),
      'It\u2019s \u201Clive\u201D \u2014 caf\u00E9 &lt;b&gt; \u2026 \u2014 &unknown;',
    );
  });
}
