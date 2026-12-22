// Layered paths from the approved state gallery. Gradient stops inherit the app accent.
part of 'glass_state.dart';

const _start = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 160">
<defs>
<linearGradient id="m0g" x1=".15" y1="0" x2=".75" y2="1">
<stop offset="0" stop-color="#fff" stop-opacity=".85"/>
<stop offset="0.25" stop-color="currentColor" stop-opacity=".83"/>
<stop offset="0.5" stop-color="currentColor" stop-opacity=".52"/>
<stop offset="0.75" stop-color="#fff" stop-opacity=".41"/>
<stop offset="1" stop-color="currentColor" stop-opacity=".82"/>
</linearGradient>
<linearGradient id="m0b" x1=".15" y1="0" x2=".75" y2="1">
<stop offset="0" stop-color="#fff" stop-opacity=".64"/>
<stop offset="0.3333333333333333" stop-color="currentColor" stop-opacity=".97"/>
<stop offset="0.6666666666666666" stop-color="currentColor" stop-opacity=".52"/>
<stop offset="1" stop-color="#692e66" stop-opacity=".56"/>
</linearGradient>
<linearGradient id="m0deep" x1=".15" y1="0" x2=".75" y2="1">
<stop offset="0" stop-color="currentColor" stop-opacity=".92"/>
<stop offset="0.5" stop-color="#6c2854" stop-opacity=".6"/>
<stop offset="1" stop-color="currentColor" stop-opacity=".64"/>
</linearGradient>
<linearGradient id="m0rim" x1=".15" y1="0" x2=".75" y2="1">
<stop offset="0" stop-color="#fff" stop-opacity=".96"/>
<stop offset="0.25" stop-color="#fff" stop-opacity=".54"/>
<stop offset="0.5" stop-color="currentColor" stop-opacity=".47"/>
<stop offset="0.75" stop-color="#fff" stop-opacity=".93"/>
<stop offset="1" stop-color="currentColor" stop-opacity=".62"/>
</linearGradient>
<linearGradient id="m0milk" x1=".15" y1="0" x2=".75" y2="1">
<stop offset="0" stop-color="#fff" stop-opacity="1"/>
<stop offset="0.5" stop-color="#fff" stop-opacity=".95"/>
<stop offset="1" stop-color="#fff" stop-opacity=".72"/>
</linearGradient>
<radialGradient id="m0ball" cx=".32" cy=".21" r=".87">
<stop offset="0" stop-color="#fff" stop-opacity="1"/>
<stop offset="0.3333333333333333" stop-color="currentColor" stop-opacity="1"/>
<stop offset="0.6666666666666666" stop-color="currentColor" stop-opacity=".78"/>
<stop offset="1" stop-color="#74325c" stop-opacity=".75"/>
</radialGradient>
</defs>
<ellipse cx="101" cy="137" rx="48" ry="5" fill="currentColor" opacity=".26"/>
<ellipse cx="36" cy="50" rx="5" ry="5" fill="url(#m0ball)" />
<ellipse cx="166" cy="39" rx="8" ry="8" fill="url(#m0ball)" />
<path d="M42 109Q43 119 52 120Q43 121 42 131Q41 121 32 120Q41 119 42 109" fill="currentColor" stroke="none" stroke-width="0" stroke-linecap="round" stroke-linejoin="round" opacity=".77"/>''';
const _end = '''<path d="M147 24Q148 35 158 36Q148 37 147 48Q146 37 136 36Q146 35 147 24" fill="url(#m0milk)" stroke="none" stroke-width="1" stroke-linecap="round" stroke-linejoin="round" />
</svg>''';
const _shapes = <String>[
  '''<g transform="rotate(13 100 84)">
<path d="M68 38h61q15 0 15 15v47q0 15 -15 15h-61q-15 0 -15 -15v-47q0 -15 15 -15Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M68 38h61q15 0 15 15v47q0 15 -15 15h-61q-15 0 -15 -15v-47q0 -15 15 -15Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M68 38h61q15 0 15 15v47q0 15 -15 15h-61q-15 0 -15 -15v-47q0 -15 15 -15Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<g transform="rotate(-9 104 84)">
<path d="M99 38Q103 30 108 38L120 62 148 66Q157 68 150 76L130 95 135 122Q136 131 128 127L103 115 79 128Q70 131 72 122L76 95 56 76Q50 69 59 67L86 62Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M99 38Q103 30 108 38L120 62 148 66Q157 68 150 76L130 95 135 122Q136 131 128 127L103 115 79 128Q70 131 72 122L76 95 56 76Q50 69 59 67L86 62Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M99 38Q103 30 108 38L120 62 148 66Q157 68 150 76L130 95 135 122Q136 131 128 127L103 115 79 128Q70 131 72 122L76 95 56 76Q50 69 59 67L86 62Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<path d="M80 81L94 78 102 61" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M80 81L94 78 102 61" fill="none" stroke="#fff" stroke-width="4" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>''',
  '''<g transform="rotate(8 100 77)">
<path d="M76 38H143Q164 38 164 59V76Q164 96 144 96H141L149 110 119 96H76Q57 96 57 77V58Q57 38 76 38Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M76 38H143Q164 38 164 59V76Q164 96 144 96H141L149 110 119 96H76Q57 96 57 77V58Q57 38 76 38Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M76 38H143Q164 38 164 59V76Q164 96 144 96H141L149 110 119 96H76Q57 96 57 77V58Q57 38 76 38Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<g transform="rotate(-6 90 93)">
<path d="M57 55H120Q142 55 142 76V96Q142 116 120 116H83L55 131 59 116Q36 116 36 94V76Q36 55 57 55Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M57 55H120Q142 55 142 76V96Q142 116 120 116H83L55 131 59 116Q36 116 36 94V76Q36 55 57 55Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M57 55H120Q142 55 142 76V96Q142 116 120 116H83L55 131 59 116Q36 116 36 94V76Q36 55 57 55Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<ellipse cx="65" cy="89" rx="4" ry="4" fill="#fff" />
<ellipse cx="89" cy="86" rx="4" ry="4" fill="#fff" />
<ellipse cx="113" cy="83" rx="4" ry="4" fill="#fff" />''',
  '''<g>
<path d="M64 74a45 45 0 1 0 90 0a45 45 0 1 0 -90 0Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M64 74a45 45 0 1 0 90 0a45 45 0 1 0 -90 0Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M64 74a45 45 0 1 0 90 0a45 45 0 1 0 -90 0Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<g>
<path d="M46 85a47 47 0 1 0 94 0a47 47 0 1 0 -94 0Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M46 85a47 47 0 1 0 94 0a47 47 0 1 0 -94 0Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M46 85a47 47 0 1 0 94 0a47 47 0 1 0 -94 0Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<path d="M93 55V86L113 98" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="8" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M93 55V86L113 98" fill="none" stroke="#fff" stroke-width="7" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>
<path d="M57 84H60M93 121V119M129 84H126" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="4" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M57 84H60M93 121V119M129 84H126" fill="none" stroke="#fff" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>''',
  '''<g transform="rotate(-14 98 76)">
<path d="M67 36h62q16 0 16 16v47q0 16 -16 16h-62q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M67 36h62q16 0 16 16v47q0 16 -16 16h-62q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M67 36h62q16 0 16 16v47q0 16 -16 16h-62q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<g transform="rotate(6 101 88)">
<path d="M63 52h76q15 0 15 15v41q0 15 -15 15h-76q-15 0 -15 -15v-41q0 -15 15 -15Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M63 52h76q15 0 15 15v41q0 15 -15 15h-76q-15 0 -15 -15v-41q0 -15 15 -15Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M63 52h76q15 0 15 15v41q0 15 -15 15h-76q-15 0 -15 -15v-41q0 -15 15 -15Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<path d="M64 92H78L88 73 100 106 113 84 122 91H136" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="7" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M64 92H78L88 73 100 106 113 84 122 91H136" fill="none" stroke="#fff" stroke-width="6" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>''',
  '''<g transform="rotate(-5 100 100)">
<path d="M54 83h93q13 0 13 13v10q0 13 -13 13h-93q-13 0 -13 -13v-10q0 -13 13 -13Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M54 83h93q13 0 13 13v10q0 13 -13 13h-93q-13 0 -13 -13v-10q0 -13 13 -13Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M54 83h93q13 0 13 13v10q0 13 -13 13h-93q-13 0 -13 -13v-10q0 -13 13 -13Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<g>
<path d="M83 38Q83 30 91 30H110Q118 30 118 38V66H137Q144 66 139 73L106 106Q101 111 95 106L62 73Q56 66 64 66H83Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M83 38Q83 30 91 30H110Q118 30 118 38V66H137Q144 66 139 73L106 106Q101 111 95 106L62 73Q56 66 64 66H83Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M83 38Q83 30 91 30H110Q118 30 118 38V66H137Q144 66 139 73L106 106Q101 111 95 106L62 73Q56 66 64 66H83Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<path d="M68 122H134" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="7" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M68 122H134" fill="none" stroke="#fff" stroke-width="6" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>''',
  '''<g transform="rotate(-16 90 80)">
<path d="M69 42h46q18 0 18 18v41q0 18 -18 18h-46q-18 0 -18 -18v-41q0 -18 18 -18Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M69 42h46q18 0 18 18v41q0 18 -18 18h-46q-18 0 -18 -18v-41q0 -18 18 -18Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M69 42h46q18 0 18 18v41q0 18 -18 18h-46q-18 0 -18 -18v-41q0 -18 18 -18Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<g transform="rotate(-44 128 99)">
<path d="M128 89h0q10 0 10 10v32q0 10 -10 10h-0q-10 0 -10 -10v-32q0 -10 10 -10Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M128 89h0q10 0 10 10v32q0 10 -10 10h-0q-10 0 -10 -10v-32q0 -10 10 -10Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M128 89h0q10 0 10 10v32q0 10 -10 10h-0q-10 0 -10 -10v-32q0 -10 10 -10Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<g>
<path d="M55 72a40 40 0 1 0 80 0a40 40 0 1 0 -80 0Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M55 72a40 40 0 1 0 80 0a40 40 0 1 0 -80 0Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M55 72a40 40 0 1 0 80 0a40 40 0 1 0 -80 0Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<path d="M65 72a30 30 0 1 0 60 0a30 30 0 1 0 -60 0Z" fill="#52194e" fill-opacity=".1" stroke="#ffffff" stroke-opacity=".6" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" />
<path d="M76 68Q80 54 92 53" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M76 68Q80 54 92 53" fill="none" stroke="#fff" stroke-width="4" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>''',
  '''<g>
<path d="M57 119Q29 114 33 89Q36 69 54 66Q62 33 96 37Q122 38 134 63Q166 61 167 91Q167 117 140 119Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M57 119Q29 114 33 89Q36 69 54 66Q62 33 96 37Q122 38 134 63Q166 61 167 91Q167 117 140 119Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M57 119Q29 114 33 89Q36 69 54 66Q62 33 96 37Q122 38 134 63Q166 61 167 91Q167 117 140 119Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<path d="M66 81Q94 57 128 79M79 95Q96 81 111 93" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="7" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M66 81Q94 57 128 79M79 95Q96 81 111 93" fill="none" stroke="#fff" stroke-width="6" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>
<ellipse cx="95" cy="106" rx="4" ry="4" fill="#fff" />
<g transform="rotate(-42 105 82)">
<g>
<path d="M104 21h0q6 0 6 6v106q0 6 -6 6h-0q-6 0 -6 -6v-106q0 -6 6 -6Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M104 21h0q6 0 6 6v106q0 6 -6 6h-0q-6 0 -6 -6v-106q0 -6 6 -6Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M104 21h0q6 0 6 6v106q0 6 -6 6h-0q-6 0 -6 -6v-106q0 -6 6 -6Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
</g>''',
  '''<g transform="rotate(-5 100 54)">
<path d="M54 34h86q12 0 12 12v15q0 12 -12 12h-86q-12 0 -12 -12v-15q0 -12 12 -12Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M54 34h86q12 0 12 12v15q0 12 -12 12h-86q-12 0 -12 -12v-15q0 -12 12 -12Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M54 34h86q12 0 12 12v15q0 12 -12 12h-86q-12 0 -12 -12v-15q0 -12 12 -12Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<g transform="rotate(-5 100 100)">
<path d="M54 80h86q12 0 12 12v15q0 12 -12 12h-86q-12 0 -12 -12v-15q0 -12 12 -12Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M54 80h86q12 0 12 12v15q0 12 -12 12h-86q-12 0 -12 -12v-15q0 -12 12 -12Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M54 80h86q12 0 12 12v15q0 12 -12 12h-86q-12 0 -12 -12v-15q0 -12 12 -12Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<path d="M61 55L92 52M62 102L88 100" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="6" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M61 55L92 52M62 102L88 100" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>
<ellipse cx="131" cy="49" rx="4" ry="4" fill="#fff" />
<ellipse cx="145" cy="105" rx="24" ry="24" fill="url(#m0ball)" />
<path d="M145 92V106" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="6" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M145 92V106" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>
<ellipse cx="145" cy="115" rx="3" ry="3" fill="#fff" />''',
  '''<path d="M71 78V57Q71 28 100 28Q129 28 129 57V73" fill="none" stroke="url(#m0rim)" stroke-width="16" stroke-linecap="round" stroke-linejoin="round" />
<path d="M71 78V57Q71 28 100 28Q129 28 129 57V73" fill="none" stroke="url(#m0b)" stroke-width="11" stroke-linecap="round" stroke-linejoin="round" />
<g transform="rotate(-5 100 95)">
<path d="M69 61h62q18 0 18 18v30q0 18 -18 18h-62q-18 0 -18 -18v-30q0 -18 18 -18Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M69 61h62q18 0 18 18v30q0 18 -18 18h-62q-18 0 -18 -18v-30q0 -18 18 -18Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M69 61h62q18 0 18 18v30q0 18 -18 18h-62q-18 0 -18 -18v-30q0 -18 18 -18Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<ellipse cx="100" cy="88" rx="8" ry="8" fill="#fff" />
<path d="M100 89V104" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="8" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M100 89V104" fill="none" stroke="#fff" stroke-width="7" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>''',
  '''<g transform="rotate(-14 98 76)">
<path d="M67 36h62q16 0 16 16v47q0 16 -16 16h-62q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M67 36h62q16 0 16 16v47q0 16 -16 16h-62q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M67 36h62q16 0 16 16v47q0 16 -16 16h-62q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<g transform="rotate(6 100 87)">
<path d="M73 48h60q20 0 20 20v38q0 20 -20 20h-60q-20 0 -20 -20v-38q0 -20 20 -20Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M73 48h60q20 0 20 20v38q0 20 -20 20h-60q-20 0 -20 -20v-38q0 -20 20 -20Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M73 48h60q20 0 20 20v38q0 20 -20 20h-60q-20 0 -20 -20v-38q0 -20 20 -20Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<ellipse cx="89" cy="77" rx="12" ry="12" fill="#fff" />
<path d="M65 109Q70 86 91 91Q108 92 110 112Z" fill="url(#m0milk)" stroke="none" stroke-width="1" stroke-linecap="round" stroke-linejoin="round" />
<path d="M120 90H160M148 78L161 90 148 103" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="7" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M120 90H160M148 78L161 90 148 103" fill="none" stroke="#fff" stroke-width="6" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>''',
  '''<g transform="rotate(-14 98 76)">
<path d="M67 36h62q16 0 16 16v47q0 16 -16 16h-62q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M67 36h62q16 0 16 16v47q0 16 -16 16h-62q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M67 36h62q16 0 16 16v47q0 16 -16 16h-62q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<g transform="rotate(5 100 86)">
<path d="M62 50h77q17 0 17 17v38q0 17 -17 17h-77q-17 0 -17 -17v-38q0 -17 17 -17Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M62 50h77q17 0 17 17v38q0 17 -17 17h-77q-17 0 -17 -17v-38q0 -17 17 -17Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M62 50h77q17 0 17 17v38q0 17 -17 17h-77q-17 0 -17 -17v-38q0 -17 17 -17Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<path d="M84 70Q83 65 90 68L117 85Q121 88 116 91L89 104Q82 108 83 101Z" fill="url(#m0milk)" stroke="none" stroke-width="1" stroke-linecap="round" stroke-linejoin="round" />
<ellipse cx="145" cy="110" rx="23" ry="23" fill="url(#m0ball)" />
<path d="M137 102L153 118M153 102L137 118" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="6" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M137 102L153 118M153 102L137 118" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>''',
  '''<g transform="rotate(-4 100 90)">
<path d="M46 63H151L141 115Q139 123 127 123H67Q52 123 51 112Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M46 63H151L141 115Q139 123 127 123H67Q52 123 51 112Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M46 63H151L141 115Q139 123 127 123H67Q52 123 51 112Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<g>
<path d="M38 80H75Q80 103 101 103Q120 103 125 80H162L154 115Q153 125 141 125H60Q48 125 46 114Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M38 80H75Q80 103 101 103Q120 103 125 80H162L154 115Q153 125 141 125H60Q48 125 46 114Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M38 80H75Q80 103 101 103Q120 103 125 80H162L154 115Q153 125 141 125H60Q48 125 46 114Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<ellipse cx="100" cy="62" rx="31" ry="31" fill="url(#m0ball)" />
<path d="M86 62L97 73 116 51" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="7" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M86 62L97 73 116 51" fill="none" stroke="#fff" stroke-width="6" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>''',
  '''<g transform="rotate(-14 98 76)">
<path d="M67 36h62q16 0 16 16v47q0 16 -16 16h-62q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M67 36h62q16 0 16 16v47q0 16 -16 16h-62q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="url(#m0b)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M67 36h62q16 0 16 16v47q0 16 -16 16h-62q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<g transform="rotate(5 100 90)">
<path d="M64 48h59q16 0 16 16v47q0 16 -16 16h-59q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="url(#m0deep)" stroke="url(#m0rim)" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 4)" opacity=".74"/>
<path d="M64 48h59q16 0 16 16v47q0 16 -16 16h-59q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="url(#m0g)" stroke="url(#m0rim)" stroke-width="3" stroke-linecap="round" stroke-linejoin="round" />
<path d="M64 48h59q16 0 16 16v47q0 16 -16 16h-59q-16 0 -16 -16v-47q0 -16 16 -16Z" fill="none" stroke="#fff" stroke-width="0.9" stroke-linecap="round" stroke-linejoin="round" opacity=".7" transform="translate(0 -1)"/>
</g>
<path d="M69 71L116 75M68 88L100 91M67 105L85 107" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="6" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M69 71L116 75M68 88L100 91M67 105L85 107" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>
<ellipse cx="141" cy="105" rx="27" ry="27" fill="url(#m0ball)" />
<path d="M154 102A14 14 0 1 0 153 113M155 92L155 102 145 101" fill="none" stroke="#3f143e" stroke-opacity=".22" stroke-width="5" stroke-linecap="round" stroke-linejoin="round" transform="translate(0 2)"/>
<path d="M154 102A14 14 0 1 0 153 113M155 92L155 102 145 101" fill="none" stroke="#fff" stroke-width="4" stroke-linecap="round" stroke-linejoin="round" opacity=".94"/>''',
];
