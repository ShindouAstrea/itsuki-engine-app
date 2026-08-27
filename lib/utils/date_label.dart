import 'package:flutter/material.dart';

/// Fecha en texto para el historial, sin depender de `intl`: son tres formatos
/// fijos en español y no hay que localizar nada más.
///
/// La hora sí se pide al framework en vez de armarla a mano, porque respeta si
/// el teléfono está configurado en 12 o en 24 horas. Escrita a mano salía
/// siempre en 24h y no coincidía con el reloj del sistema.
String formatSearchDate(BuildContext context, DateTime when) {
  final now = DateTime.now();
  final day = DateTime(when.year, when.month, when.day);
  final today = DateTime(now.year, now.month, now.day);
  final difference = today.difference(day).inDays;

  final time = TimeOfDay.fromDateTime(when).format(context);
  if (difference == 0) return 'Hoy, $time';
  if (difference == 1) return 'Ayer, $time';
  return '${_pad(when.day)}/${_pad(when.month)}/${when.year}, $time';
}

String _pad(int value) => value.toString().padLeft(2, '0');
