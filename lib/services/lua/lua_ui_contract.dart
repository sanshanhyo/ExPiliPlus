/// Shared with the standalone SDK. Node field lists omit the mandatory
/// discriminator ("type" on nodes, "op" on canvas commands).
const luaUiLimits = <String, int>{
  'maxNodes': 64,
  'maxDepth': 7,
  'maxChildren': 20,
  'maxText': 512,
  'maxAction': 64,
  'maxInput': 160,
  'maxImages': 4,
  'maxPngBytes': 49152,
  'maxImageSide': 512,
  'maxGraphicsEntries': 128,
  'maxTotalGraphicsEntries': 256,
  'maxCanvasWidth': 1024,
  'maxCanvasHeight': 512,
  'maxColumns': 6,
};

const luaUiIcons = <String>[
  'play',
  'pause',
  'favorite',
  'star',
  'home',
  'clock',
  'chart',
  'check',
  'add',
  'remove',
  'refresh',
  'bookmark',
  'info',
  'settings',
];

const _children = {'children': 'LuaNode[]'};
const _label = {'text': 'string'};
const _button = {'text': 'string', 'action': 'string'};
const _size = {'width': 'number?', 'height': 'number?'};
const _paint = {'color': 'string?', 'stroke': 'number?'};
const _point = {'x': 'number', 'y': 'number'};
const _control = {'text': 'string?', 'action': 'string'};
const luaUiNodes = <String, Map<String, String>>{
  'text': _label,
  'title': _label,
  'metric': _label,
  'badge': _label,
  'button': _button,
  'link': _button,
  'column': _children,
  'list': _children,
  'row': _children,
  'card': _children,
  'grid': {..._children, 'columns': 'integer?'},
  'stack': _children,
  'divider': {},
  'progress': {'value': 'number'},
  'dice': {'left': 'integer', 'right': 'integer'},
  'icon': {
    'name': 'string',
    'size': 'number?',
    'color': 'string?',
    'text': 'string?',
  },
  'image': {'data': 'string', ..._size, 'radius': 'number?', 'fit': 'string?'},
  'chart': {
    'values': 'number[]',
    'color': 'string?',
    'kind': 'string?',
    ..._size,
  },
  'canvas': {'commands': 'LuaCanvasOp[]', 'color': 'string?', ..._size},
  'gesture': {
    'child': 'LuaNode',
    'tap': 'string?',
    'doubleTap': 'string?',
    'secondaryTap': 'string?',
    'longPress': 'string?',
    'swipeLeft': 'string?',
    'swipeRight': 'string?',
    'swipeUp': 'string?',
    'swipeDown': 'string?',
  },
  'slider': {
    ..._control,
    'value': 'number',
    'min': 'number?',
    'max': 'number?',
    'divisions': 'integer?',
  },
  'switch': {..._control, 'value': 'boolean'},
  'input': {..._control, 'value': 'string?'},
};

const luaCanvasOps = <String, Map<String, String>>{
  'rect': {
    ..._point,
    'width': 'number',
    'height': 'number',
    'fill': 'boolean?',
    ..._paint,
  },
  'circle': {..._point, 'radius': 'number', 'fill': 'boolean?', ..._paint},
  'line': {..._point, 'x2': 'number', 'y2': 'number', ..._paint},
};
