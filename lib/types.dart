const types = {
  'Images': ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic'],
  'Videos': ['mp4', 'mkv', 'avi', 'mov', '3gp', 'webm'],
  'Audio': ['mp3', 'm4a', 'wav', 'ogg', 'flac', 'aac', 'opus'],
  'Documents': ['pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'md', 'csv'],
  'Archives': ['zip', 'rar', '7z', 'tar', 'gz'],
  'Apps': ['apk'],
};

String typeOf(String p) {
  final e = p.split('.').last.toLowerCase();
  for (final t in types.entries) {
    if (t.value.contains(e)) return t.key;
  }
  return 'Other';
}

const textTypes = [
  'txt', 'md', 'log', 'csv', 'tsv', 'json', 'xml', 'yaml', 'yml', 'toml', 'ini', 'cfg', 'conf', 'properties', 'env',
  'dart', 'kt', 'kts', 'java', 'c', 'h', 'cpp', 'hpp', 'cs', 'py', 'js', 'mjs', 'ts', 'jsx', 'tsx', 'html', 'htm', 'css',
  'scss', 'php', 'rb', 'go', 'rs', 'swift', 'sh', 'bat', 'ps1', 'sql', 'gradle', 'srt', 'vtt', 'sub', 'lrc', 'm3u', 'vcf', 'ics', 'tex', 'svg', 'gitignore',
];

bool isText(String p) => textTypes.contains(p.split('.').last.toLowerCase());
