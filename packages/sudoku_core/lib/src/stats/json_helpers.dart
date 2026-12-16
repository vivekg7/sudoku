/// Lenient readers for persisted JSON.
///
/// Saved data outlives the code that wrote it: an enum value can be renamed
/// or removed, a file can be hand-edited, an export can come from a newer
/// app. These helpers let callers degrade a single bad value or record
/// instead of failing the whole file.
library;

/// Looks up an enum value by [name], or returns null when [name] is not a
/// string or names no value in [values].
///
/// Unlike `values.byName`, an unknown name never throws.
T? enumByNameOrNull<T extends Enum>(List<T> values, Object? name) {
  if (name is! String) return null;
  for (final value in values) {
    if (value.name == name) return value;
  }
  return null;
}

/// Reads a `{enumName: count}` map, silently dropping entries whose key is an
/// unknown enum name or whose count is not a number.
Map<T, int> enumCountMap<T extends Enum>(List<T> values, Object? json) {
  final result = <T, int>{};
  if (json is! Map) return result;
  for (final e in json.entries) {
    final key = enumByNameOrNull(values, e.key);
    final count = e.value;
    if (key == null || count is! num) continue;
    result[key] = count.toInt();
  }
  return result;
}

/// Writes a `{enumName: count}` map.
Map<String, int> enumCountMapToJson<T extends Enum>(Map<T, int> map) => {
  for (final e in map.entries) e.key.name: e.value,
};

/// Serialises a timestamp for storage: always UTC, so a file moved between
/// time zones (or read after a DST change) keeps the same instant.
String timestampToJson(DateTime time) => time.toUtc().toIso8601String();

/// Parses a stored timestamp written either as UTC (`...Z`, current format)
/// or as a local time without offset (written before v1.7.0). Returns the
/// instant in local time, which is what the UI displays. Returns null for
/// anything unparseable.
DateTime? timestampFromJson(Object? json) {
  if (json is! String) return null;
  return DateTime.tryParse(json)?.toLocal();
}

/// Reads an int that may have been written as a double (e.g. by a
/// hand-edited file), or returns null.
int? intOrNull(Object? json) => json is num ? json.toInt() : null;

/// Thrown by `fromJson` constructors when a record is too damaged to use.
///
/// Store loaders catch it per record so the rest of the file still loads.
class RecordFormatException extends FormatException {
  const RecordFormatException(super.message);
}
