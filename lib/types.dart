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
