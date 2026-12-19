import 'package:flutter_test/flutter_test.dart';
import 'package:ruqiclass_p0/p2_effects.dart';

void main() {
  test('Gaussian radius declines visibly throughout the marked interval', () {
    double radius(double progress) =>
        12 * p2TopBlurStrength(100 + 42 * progress, 100, 142);
    expect(radius(0), 12);
    expect(radius(1), 0);
    // Reject a long nearly-flat shoulder followed by an abrupt clear edge.
    expect(radius(.25), inInclusiveRange(6, 9));
    expect(radius(.50), inInclusiveRange(2, 4));
    expect(radius(.75), inInclusiveRange(.25, 1));
    for (var i = 0; i < 1000; i++) {
      expect(
        radius((i + 1) / 1000),
        lessThanOrEqualTo(radius(i / 1000) + 1e-10),
      );
    }
    expect(radius(.001), greaterThan(11.99));
    expect(radius(.999), lessThan(.001));
  });
}
