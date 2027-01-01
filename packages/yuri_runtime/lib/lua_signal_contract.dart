import 'package:yuri_runtime/lua_operation.dart';

/// Limits shared by the audio analyzer, compute operations and SDK schema.
const luaSignalLimits = {
  'wavBytes': 8 * 1024 * 1024,
  'audioWindowMs': 500,
  'waveformBuckets': 64,
  'maxSpectrumBands': 64,
  'maxTextBytes': 16384,
};

const luaComputeStats = LuaOperation(
  '有限数列的计数、和、范围、均值、中位数、总体方差、标准差与分位数，最多 1024 项',
  args: {'values': 'number[]', 'percentile': 'number? 0..1 default .95'},
  resultFields: {
    'count': 'integer',
    'sum': 'number',
    'min': 'number',
    'max': 'number',
    'mean': 'number',
    'median': 'number',
    'variance': 'number',
    'stddev': 'number',
    'quantile': 'number',
  },
);
const luaComputeSimilarity = LuaOperation(
  'Unicode 码点编辑距离相似度 0–1，每串最多 256 个码点',
  args: {'left': 'string', 'right': 'string'},
  result: 'number',
);
const luaComputeTime = LuaOperation(
  'Unix 秒或带时区 ISO 8601 字符串转 UTC 日期、星期与日历字段；可指定偏移分钟',
  args: {
    'timestamp': 'integer?',
    'iso': 'string?',
    'offsetMinutes': 'integer?',
  },
  resultFields: {
    'timestamp': 'integer',
    'iso': 'string',
    'year': 'integer',
    'month': 'integer',
    'day': 'integer',
    'weekday': 'integer',
    'hour': 'integer',
    'minute': 'integer',
    'second': 'integer',
    'offsetMinutes': 'integer',
  },
);
const luaComputeCodec = LuaOperation(
  '受限 UTF-8 文本转换：base64.encode、base64.decode、json.encode、json.decode、csv.decode、csv.encode',
  args: {'format': 'string', 'value': 'any'},
  result: 'any',
);
const luaComputeMatrix = LuaOperation(
  '矩形矩阵转置或与另一矩阵相乘，每维最多 16',
  args: {'left': 'number[][]', 'right': 'number[][]?'},
  result: 'number[][]',
);
