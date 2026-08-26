/// Fecha en texto para el historial, sin depender de `intl`: son tres formatos
/// fijos en español y no hay que localizar nada más.
String formatSearchDate(DateTime when) {
  final now = DateTime.now();
  final day = DateTime(when.year, when.month, when.day);
  final today = DateTime(now.year, now.month, now.day);
  final difference = today.difference(day).inDays;

  final time = '${_pad(when.hour)}:${_pad(when.minute)}';
  if (difference == 0) return 'Hoy, $time';
  if (difference == 1) return 'Ayer, $time';
  return '${_pad(when.day)}/${_pad(when.month)}/${when.year}, $time';
}

String _pad(int value) => value.toString().padLeft(2, '0');
