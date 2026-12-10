// Where and how each answer goes on the form image. Port of the layout rules in public/js/render.js.
// Pure: returns drawing operations in page fractions; the app paints them on a canvas (or, later, a PDF page).

import 'format.dart';
import 'skill.dart';

sealed class DrawOp {
  final String fieldId;
  const DrawOp(this.fieldId);
}

/// Cover a printed placeholder (such as DD | MM | YYYY) with white before writing.
class EraseOp extends DrawOp {
  final FormBox box;
  const EraseOp(super.fieldId, this.box);
}

/// Tick a printed tick box.
class TickOp extends DrawOp {
  final FormBox box;
  const TickOp(super.fieldId, this.box);
}

/// One character per cell, [count] equal cells across [box].
class CellsOp extends DrawOp {
  final String text;
  final FormBox box;
  final int count;
  const CellsOp(super.fieldId, this.text, this.box, this.count);
}

/// Free text, shrunk to fit [box].
class FittedOp extends DrawOp {
  final String text;
  final FormBox box;
  const FittedOp(super.fieldId, this.text, this.box);
}

/// What goes in the cells: dates lose their slashes, everything else loses spaces.
String cellChars(SkillField field, String value) =>
    field.type == 'date' ? value.replaceAll('/', '') : value.replaceAll(RegExp(r'\s+'), '');

/// Split text into rows of at most [n] characters, breaking at spaces where possible.
List<String> splitForCells(String text, int n) {
  final rows = <String>[];
  var row = '';
  for (final word in text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty)) {
    var w = word;
    while (w.length > n) {
      // a very long word is cut at the cell limit
      if (row.isNotEmpty) {
        rows.add(row);
        row = '';
      }
      rows.add(w.substring(0, n));
      w = w.substring(n);
    }
    if (w.isEmpty) continue;
    if (row.isEmpty) {
      row = w;
    } else if (row.length + 1 + w.length <= n) {
      row = '$row $w';
    } else {
      rows.add(row);
      row = w;
    }
  }
  if (row.isNotEmpty) rows.add(row);
  return rows;
}

/// Drawing operations for every answered field of [form]. [values] are by field id, as Session.values().
List<DrawOp> layoutAnswers(FormSkill form, Map<String, String> values) {
  final ops = <DrawOp>[];
  for (final field in form.fields) {
    final value = values[field.id];
    if (value == null || value.isEmpty) continue;
    if (field.erase) ops.add(EraseOp(field.id, field.box));

    final tick = field.optionBoxes[value];
    if (tick != null) {
      ops.add(TickOp(field.id, tick));
      continue;
    }

    final cells = field.cells ?? 0;
    if (field.rows.isNotEmpty && cells > 0) {
      // Multi-row cell blocks (address): fill row by row
      final rows = splitForCells(value.toUpperCase(), cells);
      if (rows.length <= field.rows.length) {
        for (var r = 0; r < rows.length; r++) {
          ops.add(CellsOp(field.id, rows[r], field.rows[r], cells));
        }
      } else {
        // Too long for the cells: write it freely across the rows instead of cutting it off
        final first = field.rows.first;
        final last = field.rows.last;
        ops.add(FittedOp(field.id, value, FormBox(first.x, first.y, first.w, last.y + last.h - first.y)));
      }
      continue;
    }
    final chars = cells > 0 ? cellChars(field, value) : '';
    if (cells > 0 && chars.length <= cells) {
      ops.add(CellsOp(field.id, chars, field.box, cells));
    } else if (cells > 0) {
      // Longer than the printed boxes: one character per slot, evenly spread across the row
      ops.add(CellsOp(field.id, chars, field.box, chars.length));
    } else {
      ops.add(FittedOp(field.id, displayValue(field, value), field.box));
    }
  }
  return ops;
}
