const ICONS = {
  dashboard:
    '<rect x="3" y="3" width="7.5" height="7.5" rx="1.8"/><rect x="13.5" y="3" width="7.5" height="7.5" rx="1.8"/><rect x="13.5" y="13.5" width="7.5" height="7.5" rx="1.8"/><rect x="3" y="13.5" width="7.5" height="7.5" rx="1.8"/>',
  calendar:
    '<rect x="3" y="5" width="18" height="16" rx="2.5"/><path d="M16 3v4M8 3v4M3 10h18"/>',
  'calendar-plus':
    '<rect x="3" y="5" width="18" height="16" rx="2.5"/><path d="M16 3v4M8 3v4M3 10h18M12 13v6M9 16h6"/>',
  folder:
    '<path d="M3 7.5A2.5 2.5 0 0 1 5.5 5H9l2 2.2h7.5A2.5 2.5 0 0 1 21 9.7v7.8a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 17.5z"/>',
  wallet:
    '<path d="M19 7V5.5A2.5 2.5 0 0 0 16.5 3H5a2 2 0 0 0 0 4h14a2 2 0 0 1 2 2v8.5a2.5 2.5 0 0 1-2.5 2.5h-14A2.5 2.5 0 0 1 2 17.5V5"/><path d="M16 11.5h5v4h-5a2 2 0 0 1 0-4z"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  search: '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.2-3.2"/>',
  bell:
    '<path d="M18 8a6 6 0 0 0-12 0c0 7-3 8-3 8h18s-3-1-3-8"/><path d="M13.7 21a2 2 0 0 1-3.4 0"/>',
  play: '<path d="M7 4l12 8-12 8z"/>',
  info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/>',
  sun:
    '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.42 1.42M17.66 17.66l1.41 1.41M2 12h2M20 12h2M4.93 19.07l1.42-1.42M17.66 6.34l1.41-1.41"/>',
  moon: '<path d="M21 12.8A8.5 8.5 0 1 1 11.2 3a6.7 6.7 0 0 0 9.8 9.8z"/>',
  sliders:
    '<path d="M4 6h9M18 6h2M4 12h2M11 12h9M4 18h6M15 18h5"/><circle cx="15.5" cy="6" r="2"/><circle cx="8.5" cy="12" r="2"/><circle cx="12.5" cy="18" r="2"/>',
  'chevron-left': '<path d="m15 18-6-6 6-6"/>',
  'chevron-right': '<path d="m9 18 6-6-6-6"/>',
  'chevron-down': '<path d="m6 9 6 6 6-6"/>',
  check: '<path d="m5 12.5 4.5 4.5L19 7.5"/>',
  x: '<path d="M6 6l12 12M18 6 6 18"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3.2 2"/>',
  pencil:
    '<path d="M12 20h9"/><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L8 18l-4 1 1-4z"/>',
  trash:
    '<path d="M4 7h16M10 11v6M14 11v6M6 7l1 13h10l1-13M9 7V4h6v3"/>',
  download: '<path d="M12 3v12M7 10l5 5 5-5M4 21h16"/>',
  upload: '<path d="M12 21V9M7 14l5-5 5 5M4 3h16"/>',
  rotate: '<path d="M3 12a9 9 0 1 0 3-6.7L3 8"/><path d="M3 3v5h5"/>',
  'alert-triangle':
    '<path d="M12 9v4M12 17h.01"/><path d="M10.3 3.9 2.4 18a2 2 0 0 0 1.7 3h15.8a2 2 0 0 0 1.7-3L13.7 3.9a2 2 0 0 0-3.4 0z"/>',
  'file-text':
    '<path d="M14 2H6a2 2 0 0 0-2 2v16a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V8z"/><path d="M14 2v6h6M8 13h8M8 17h6"/>',
  inbox: '<path d="M4 4h16v16H4z"/><path d="M4 13h5l1 3h4l1-3h5"/>',
  'more-horizontal':
    '<circle cx="5" cy="12" r="1.3" fill="currentColor" stroke="none"/><circle cx="12" cy="12" r="1.3" fill="currentColor" stroke="none"/><circle cx="19" cy="12" r="1.3" fill="currentColor" stroke="none"/>',
  'arrow-right': '<path d="M5 12h14M13 6l6 6-6 6"/>',
  'arrow-up-right': '<path d="M7 17 17 7M8 7h9v9"/>',
  'minus-circle': '<circle cx="12" cy="12" r="9"/><path d="M8 12h8"/>',
  'plus-circle': '<circle cx="12" cy="12" r="9"/><path d="M12 8v8M8 12h8"/>',
  'check-circle': '<circle cx="12" cy="12" r="9"/><path d="m8 12 2.7 2.7L16 9"/>',
  'trending-up': '<path d="M3 17l6-6 4 4 8-8"/><path d="M15 7h6v6"/>',
  'trending-down': '<path d="M3 7l6 6 4-4 8 8"/><path d="M15 17h6v-6"/>',
  utensils:
    '<path d="M4 3v6a3 3 0 0 0 6 0V3M7 3v18M17 3c-2 3-2 7 0 9M17 3v18"/>',
  bus:
    '<rect x="4" y="3" width="16" height="15" rx="3"/><path d="M4 11h16M8 18v2M16 18v2M8 8h8"/><circle cx="8" cy="14.5" r="1" fill="currentColor" stroke="none"/><circle cx="16" cy="14.5" r="1" fill="currentColor" stroke="none"/>',
  home: '<path d="M3 11l9-8 9 8"/><path d="M5 10v10h14V10"/><path d="M10 20v-6h4v6"/>',
  'shopping-bag':
    '<path d="M6 8h12l1 12H5z"/><path d="M9 9V6a3 3 0 0 1 6 0v3"/>',
  ticket:
    '<path d="M3 9a2 2 0 0 0 0 6v3h18v-3a2 2 0 0 0 0-6V6H3z"/><path d="M14 6v3M14 15v3"/>',
  'heart-pulse':
    '<path d="M20.8 5.6a5 5 0 0 0-7.1 0L12 7.3l-1.7-1.7a5 5 0 1 0-7.1 7.1L12 21l8.8-8.3a5 5 0 0 0 0-7.1z"/><path d="M3.5 12h5l1.5-3 3 6 1.5-3h6"/>',
  'book-open':
    '<path d="M2 4h6a4 4 0 0 1 4 4v13a4 4 0 0 0-4-3H2z"/><path d="M22 4h-6a4 4 0 0 0-4 4v13a4 4 0 0 1 4-3h6z"/>',
  briefcase:
    '<rect x="3" y="7" width="18" height="13" rx="2"/><path d="M8 7V5a2 2 0 0 1 2-2h4a2 2 0 0 1 2 2v2M3 13h18"/>',
  award: '<circle cx="12" cy="9" r="6"/><path d="M8.5 14 7 22l5-3 5 3-1.5-8"/>',
  target: '<circle cx="12" cy="12" r="9"/><circle cx="12" cy="12" r="5"/><circle cx="12" cy="12" r="1.2" fill="currentColor" stroke="none"/>',
  list: '<path d="M8 6h13M8 12h13M8 18h13"/><path d="M3 6h.01M3 12h.01M3 18h.01"/>',
  'bar-chart': '<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>',
  cloud: '<path d="M17.5 19H7a4 4 0 0 1-.6-7.96A5.5 5.5 0 0 1 17.1 9.6 4.7 4.7 0 0 1 17.5 19z"/>',
  'cloud-sun':
    '<circle cx="9" cy="8" r="3"/><path d="M9 2.5V3M3.5 8H4M4.4 3.4l.5.5M13.6 3.4l-.5.5"/><path d="M8 20h9a3.5 3.5 0 0 0 .5-6.96A5 5 0 0 0 8 14.3 3.2 3.2 0 0 0 8 20z"/>',
  'cloud-moon':
    '<path d="M19 14A6.5 6.5 0 0 1 11.5 6a5.5 5.5 0 0 0 7.5 8z"/><path d="M8 20h8.5a3.2 3.2 0 0 0 .4-6.35A4.5 4.5 0 0 0 8.8 15 2.75 2.75 0 0 0 8 20z"/>',
  'cloud-rain':
    '<path d="M17.5 16H7a4 4 0 0 1-.6-7.9A5.5 5.5 0 0 1 17 6.6 4.7 4.7 0 0 1 17.5 16z"/><path d="M8 19v2M12 19v2M16 19v2"/>',
  'cloud-snow':
    '<path d="M17.5 16H7a4 4 0 0 1-.6-7.9A5.5 5.5 0 0 1 17 6.6 4.7 4.7 0 0 1 17.5 16z"/><path d="M8 20h.01M12 20h.01M16 20h.01"/>',
  'cloud-lightning':
    '<path d="M17.5 15H7a4 4 0 0 1-.6-7.9A5.5 5.5 0 0 1 17 5.6 4.7 4.7 0 0 1 17.5 15z"/><path d="m12 14.5-2 3.3h3.2L11.5 22"/>',
  fog: '<path d="M4 8h16M3 12h18M5 16h14M7 20h10"/>',
  'map-pin':
    '<path d="M12 21s7-6.1 7-11a7 7 0 1 0-14 0c0 4.9 7 11 7 11z"/><circle cx="12" cy="10" r="2.5"/>',
  pin: '<path d="M9 3h6l-1 6 4 3v2H6v-2l4-3z"/><path d="M12 14v7"/>',
  tag: '<path d="M3 12V4a1 1 0 0 1 1-1h8l9 9-9 9z"/><circle cx="7.5" cy="7.5" r="1.2"/>',
  eye: '<path d="M2 12s3.6-6.5 10-6.5S22 12 22 12s-3.6 6.5-10 6.5S2 12 2 12z"/><circle cx="12" cy="12" r="2.8"/>',
  mic: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0"/><path d="M12 18v3M8.5 21h7"/>',
  paperclip:
    '<path d="M20.5 11.5 12 20a5.5 5.5 0 0 1-7.8-7.8l8.8-8.8a3.7 3.7 0 0 1 5.2 5.2l-8.6 8.6a1.9 1.9 0 0 1-2.7-2.7l7.8-7.8"/>',
  image:
    '<rect x="3" y="4" width="18" height="16" rx="2.5"/><circle cx="8.5" cy="9.5" r="1.6"/><path d="m4 17 5-4.5 3.5 3 3-2.5L20 17"/>',
  send: '<path d="M21 3 3 10.5l7.5 3L14 21z"/><path d="M21 3 10.5 13.5"/>',
  stop: '<rect x="6" y="6" width="12" height="12" rx="2"/>',
  sparkles:
    '<path d="M12 3.5 13.8 8 18.5 10 13.8 12 12 16.5 10.2 12 5.5 10l4.7-2z"/><path d="M19 15.5l.8 1.9 1.9.8-1.9.8-.8 1.9-.8-1.9-1.9-.8 1.9-.8z"/><path d="M5 16.5l.6 1.4 1.4.6-1.4.6L5 20.5l-.6-1.4-1.4-.6 1.4-.6z"/>',
  bot:
    '<rect x="4" y="8" width="16" height="11" rx="3"/><path d="M12 4v4"/><circle cx="12" cy="3" r="1"/><circle cx="9" cy="13.5" r="1"/><circle cx="15" cy="13.5" r="1"/><path d="M9 16.5h6"/>',
  copy:
    '<rect x="9" y="9" width="11" height="11" rx="2"/><path d="M5 15V6a2 2 0 0 1 2-2h9"/>',
};

export function icon(name, size = 18, className = '') {
  const body = ICONS[name] || ICONS['more-horizontal'];
  return `<svg class="icon${className ? ` ${className}` : ''}" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" focusable="false">${body}</svg>`;
}

export function brandMark(size = 38) {
  return `<span class="brand-mark" style="width:${size}px;height:${size}px" aria-hidden="true"><svg width="${size}" height="${size}" viewBox="0 0 512 512" fill="none" stroke="currentColor" stroke-width="38" stroke-linecap="round" stroke-linejoin="round"><rect x="101" y="134" width="126" height="244" rx="33"/><path d="M101 256h126"/><path d="M279 170h112"/><path d="M335 116v254c0 22-16 34-42 30l-24-4"/><circle cx="397" cy="320" r="34" fill="#e26043" stroke="none"/></svg></span>`;
}
