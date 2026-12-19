import 'dart:convert';

// Integer nano-dollars: do not accumulate floating point billing errors.
const aiBudgetNanos = 250000000;
const aiWeeklyBudgetNanos = 1100000000;
// User-supplied provider pricing, 2026-10-15, dollars per million tokens.
const aiDeepSeekPrices = AiPrices(
  input: 350,
  output: 2000,
  cached: 20,
  write: 0,
);
const aiSolPrices = AiPrices(
  input: 500,
  output: 2500,
  cached: 25,
  write: 625,
  longContext: true,
);
const aiHighestRate = 500;

class AiPrices {
  const AiPrices({
    this.input = 100,
    this.output = 500,
    this.cached = 10,
    this.write = 125,
    this.longContext = false,
  });
  final int input, output, cached, write;
  final bool longContext;
  int get reservationRate => longContext
      ? (output * 3 ~/ 2 > input * 2 ? output * 3 ~/ 2 : input * 2)
      : highest;
  AiPrices forInput(int tokens) => longContext && tokens > 272000
      ? AiPrices(
          input: input * 2,
          output: output * 3 ~/ 2,
          cached: cached * 2,
          write: write * 2,
        )
      : this;
  int get highest =>
      [input, output, cached, write, 1].reduce((a, b) => a > b ? a : b);
  factory AiPrices.fromDollars({
    required num input,
    required num output,
    required num cached,
  }) {
    int rate(num n) {
      if (!n.isFinite || n < 0 || n > 1000) {
        throw ArgumentError('价格应为0到1000之间的数字。');
      }
      return (n * 1000).ceil();
    }

    final i = rate(input), o = rate(output), c = rate(cached);
    return AiPrices(input: i, output: o, cached: c, write: i > o ? i : o);
  }
  Map<String, int> toJson() => {
    'input': input,
    'output': output,
    'cached': cached,
    'write': write,
  };
  factory AiPrices.fromJson(Map<String, dynamic> m) {
    int v(String name) {
      final n = m[name];
      if (n is! int || n < 0 || n > 1000000) throw ArgumentError('价格格式无效。');
      return n;
    }

    return AiPrices(
      input: v('input'),
      output: v('output'),
      cached: v('cached'),
      write: v('write'),
    );
  }
}

String aiDay(DateTime now) => now
    .toUtc()
    .add(const Duration(hours: 8))
    .toIso8601String()
    .substring(0, 10);

int aiReserveNanos(
  List<Map<String, dynamic>> messages,
  int maxOutput, {
  AiPrices prices = const AiPrices(),
}) {
  // UTF8 bytes bound ordinary text tokens conservatively. Input is not output:
  // pricing the entire context at the output rate inflated failed requests.
  final input =
      utf8.encode(jsonEncode(messages)).length + messages.length * 32 + 512;
  final rates = prices.forInput(input);
  // Cache creation may be charged additionally; keep that allowance until the
  // gateway's convention is known. The output allowance includes reasoning.
  return input * (rates.input + rates.write) + maxOutput * rates.output;
}

class AiUsage {
  const AiUsage(this.costNanos, this.tokens);
  final int costNanos, tokens;
  static AiUsage? fromJson(
    Object? value, {
    AiPrices prices = const AiPrices(),
  }) {
    if (value is! Map) return null;
    int? count(Object? v) => v is int && v >= 0 && v <= 1000000000 ? v : null;
    final input = count(value['prompt_tokens'] ?? value['input_tokens']);
    final output = count(value['completion_tokens'] ?? value['output_tokens']);
    final total = count(value['total_tokens']);
    if ((value.containsKey('prompt_tokens') ||
                value.containsKey('input_tokens')) &&
            input == null ||
        (value.containsKey('completion_tokens') ||
                value.containsKey('output_tokens')) &&
            output == null) {
      return null;
    }
    if (input == null || output == null) {
      return total == null
          ? null
          : AiUsage(total * prices.reservationRate, total);
    }
    final detail =
        value['prompt_tokens_details'] ?? value['input_tokens_details'];
    final cached =
        count(
          detail is Map
              ? detail['cached_tokens'] ?? value['cache_read_input_tokens']
              : value['cache_read_input_tokens'],
        ) ??
        0;
    final writes =
        count(
          value['cache_creation_input_tokens'] ??
              value['created_cache_tokens'] ??
              (detail is Map
                  ? detail['cache_write_tokens'] ??
                        detail['created_cache_tokens']
                  : null),
        ) ??
        0;
    final rates = prices.forInput(input);
    // Some gateways count cache creation additionally, others inside prompt.
    // Charge it additionally until this provider's invoice convention is known.
    final boundedCached = cached.clamp(0, input);
    final extra = ((total ?? input + output) - input - output).clamp(
      0,
      1000000000,
    );
    return AiUsage(
      (input - boundedCached) * rates.input +
          boundedCached * rates.cached +
          output * rates.output +
          writes * rates.write +
          extra * rates.highest,
      total ?? input + output,
    );
  }
}

String aiWeekStart(String day) {
  final d = DateTime.parse('${day}T00:00:00Z');
  return d
      .subtract(Duration(days: d.weekday - 1))
      .toIso8601String()
      .substring(0, 10);
}

class AiQuotaSnapshot {
  const AiQuotaSnapshot(this.day, this.daySpent, this.weekSpent);
  final String day;
  final int daySpent, weekSpent;
}

String aiPercent(int remaining, int limit) =>
    '${((remaining / limit).clamp(0.0, 1.0) * 100).toStringAsFixed(2)}%';

class AiQuotaClock {
  AiQuotaClock(DateTime now, {String? effectiveDay}) {
    final utc = now.toUtc(), local = utc.add(const Duration(hours: 8));
    final midnight =
        effectiveDay != null && effectiveDay.compareTo(aiDay(now)) > 0
        ? DateTime.parse('${effectiveDay}T00:00:00Z')
        : DateTime.utc(local.year, local.month, local.day);
    daily = midnight
        .add(const Duration(days: 1))
        .subtract(const Duration(hours: 8))
        .difference(utc);
    weekly = midnight
        .add(Duration(days: 8 - midnight.weekday))
        .subtract(const Duration(hours: 8))
        .difference(utc);
  }
  late final Duration daily, weekly;
  String get dailyText => format(daily);
  String get weeklyText => format(weekly, days: true);
  static String format(Duration remaining, {bool days = false}) {
    var mins = remaining.isNegative
        ? 0
        : (remaining.inMilliseconds / 60000).ceil();
    final d = mins ~/ 1440;
    if (days) mins %= 1440;
    final h = mins ~/ 60, m = mins % 60;
    if (days && d > 0) return '$d 天 $h 小时 $m 分钟';
    if (h > 0) return '$h 小时 $m 分钟';
    return '$m 分钟';
  }
}
