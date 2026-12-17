String? validateAuthName(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return 'Nama lengkap wajib diisi.';
  }
  if (trimmed.length < 3) {
    return 'Nama minimal terdiri dari 3 karakter.';
  }
  return null;
}

String? validateAuthEmail(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return 'Alamat email wajib diisi.';
  }
  final emailRegex = RegExp(r'^[\w\-.]+@([\w-]+\.)+[\w-]{2,4}$');
  if (!emailRegex.hasMatch(trimmed)) {
    return 'Format alamat email tidak valid.';
  }
  return null;
}

String? validateLoginPassword(String? value) {
  final password = value ?? '';
  if (password.isEmpty) {
    return 'Kata sandi wajib diisi.';
  }
  if (password.length < 8) {
    return 'Kata sandi minimal 8 karakter.';
  }
  return null;
}

String? validateRegisterPassword(String? value) {
  final loginError = validateLoginPassword(value);
  if (loginError != null) return loginError;

  final password = value!;
  final hasLetter = RegExp(r'[A-Za-z]').hasMatch(password);
  final hasDigit = RegExp(r'[0-9]').hasMatch(password);
  if (!hasLetter || !hasDigit) {
    return 'Kata sandi harus mengandung huruf dan angka.';
  }
  return null;
}

String? validateConfirmPassword(String? value, String password) {
  final confirm = value ?? '';
  if (confirm.isEmpty) {
    return 'Konfirmasi kata sandi wajib diisi.';
  }
  if (confirm != password) {
    return 'Konfirmasi kata sandi tidak cocok.';
  }
  return null;
}

String? validateAccessTokenInput(String? value) {
  final trimmed = value?.trim() ?? '';
  if (trimmed.isEmpty) {
    return 'Token akses wajib diisi.';
  }
  final parts = trimmed.split('.');
  if (parts.length != 3 || parts.any((part) => part.isEmpty)) {
    return 'Format token tidak valid (harus terdiri dari 3 bagian).';
  }
  return null;
}
