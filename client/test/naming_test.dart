import 'package:flutter_test/flutter_test.dart';
import 'package:themeshift_client/core/naming.dart';

void main() {
  group('slugify', () {
    test('keeps CJK by default for Python-compatible naming rules', () {
      expect(slugify('超拟圆'), '超拟圆');
      expect(slugify('a/b:c'), 'a_b_c');
      expect(slugify('   '), 'theme');
      expect(slugify('CON'), '_CON');
    });

    test('drops non-ASCII characters for export file names', () {
      expect(slugify('晨光图标', asciiOnly: true), 'theme');
      expect(
        slugify('晨光图标', asciiOnly: true, fallback: 'icon_pack'),
        'icon_pack',
      );
      expect(slugify('晨光 Icons 2.0 / 样机', asciiOnly: true), 'Icons_2.0');
      expect(slugify('a/b:c', asciiOnly: true), 'a_b_c');
      expect(slugify('   ', asciiOnly: true), 'theme');
      expect(slugify('CON', asciiOnly: true), '_CON');
      expect(slugify('ThemeShift 主题包 1.0', asciiOnly: true), 'ThemeShift_1.0');
    });
  });
}
