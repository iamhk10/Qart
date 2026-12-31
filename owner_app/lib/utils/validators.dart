final _slug = RegExp(r'^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$');
final _tableNo = RegExp(r'^[A-Za-z0-9-]{1,12}$');
final _phone = RegExp(r'^[6-9]\d{9}$');

/// "Chai Junction!" -> "chai-junction".
String slugify(String name) {
  var slug = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  if (slug.length > 40) slug = slug.substring(0, 40).replaceAll(RegExp(r'-+$'), '');
  return slug;
}

String? validateSlug(String? value) => _slug.hasMatch(value ?? '')
    ? null
    : '3 to 40 characters: a-z, 0-9 and hyphens';

String? validateRequired(String? value) => (value ?? '').trim().isEmpty ? 'Required' : null;

String? validatePhone(String? value) =>
    _phone.hasMatch((value ?? '').trim()) ? null : 'Enter a 10-digit mobile number';

String? validateTableNo(String? value) =>
    _tableNo.hasMatch((value ?? '').trim()) ? null : 'Letters, numbers or hyphen, up to 12';

String? Function(String?) validateNumber({num min = 0, num max = 1000000, bool whole = false, bool optional = false}) {
  return (value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return optional ? null : 'Required';
    final number = whole ? int.tryParse(text) : num.tryParse(text);
    if (number == null || number < min || number > max) return 'Enter a number from $min to $max';
    return null;
  };
}

/// Zero padded table numbers: 1 -> "01".
String tableNumber(int index) => index.toString().padLeft(2, '0');
