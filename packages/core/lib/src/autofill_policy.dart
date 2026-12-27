part of 'local_vault.dart';

String normalizeAutofillHost(String input) {
  if (input.isEmpty ||
      input.length > 2048 ||
      input.trim() != input ||
      RegExp(r'[\s\\\x00-\x1f\x7f]').hasMatch(input)) {
    throw const VaultDataException();
  }
  final uri = Uri.tryParse(input.contains('://') ? input : 'https://$input');
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.host.isEmpty ||
      (uri.hasPort && uri.port != 443) ||
      uri.hasFragment ||
      uri.host.endsWith('.')) {
    throw const VaultDataException();
  }
  final host = uri.host.toLowerCase();
  if (host.length > 253 ||
      !RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)*$').hasMatch(host) ||
      host
          .split('.')
          .any((v) => v.length > 63 || v.startsWith('-') || v.endsWith('-'))) {
    throw const VaultDataException();
  }
  return host;
}

final class AutofillAssociation {
  AutofillAssociation({
    required this.package,
    required this.certificate,
    required this.browser,
  }) {
    if (package.length > 200 ||
        !RegExp(r'^[a-zA-Z][a-zA-Z0-9_]*(\.[a-zA-Z][a-zA-Z0-9_]*)+$')
            .hasMatch(package) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(certificate)) {
      throw const VaultDataException();
    }
  }
  final String package, certificate;
  final bool browser;
  Map<String, Object> toJson() => {
    'package': package,
    'certificate': certificate,
    'browser': browser,
  };
  factory AutofillAssociation.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value.length != 3 ||
        value['package'] is! String ||
        value['certificate'] is! String ||
        value['browser'] is! bool) {
      throw const VaultDataException();
    }
    return AutofillAssociation(
      package: value['package'] as String,
      certificate: value['certificate'] as String,
      browser: value['browser'] as bool,
    );
  }
}

final class AutofillPolicy {
  AutofillPolicy({
    List<AutofillAssociation> associations = const [],
    List<String> additionalHosts = const [],
  }) : associations = List.unmodifiable(associations),
       additionalHosts = List.unmodifiable(
         additionalHosts.map(normalizeAutofillHost),
       ) {
    if (associations.length > 32 ||
        additionalHosts.length > 16 ||
        associations
                .map((v) => '${v.package}:${v.certificate}:${v.browser}')
                .toSet()
                .length !=
            associations.length ||
        this.additionalHosts.toSet().length != this.additionalHosts.length) {
      throw const VaultDataException();
    }
  }
  final List<AutofillAssociation> associations;
  final List<String> additionalHosts;
  Map<String, Object> toJson() => {
    'associations': [for (final item in associations) item.toJson()],
    'additionalHosts': additionalHosts,
  };
  factory AutofillPolicy.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value.length != 2 ||
        value['associations'] is! List ||
        value['additionalHosts'] is! List) {
      throw const VaultDataException();
    }
    return AutofillPolicy(
      associations: [
        for (final item in value['associations'] as List)
          AutofillAssociation.fromJson(item),
      ],
      additionalHosts: List<String>.from(value['additionalHosts'] as List),
    );
  }
}

final class AutofillTarget {
  AutofillTarget({
    required this.package,
    required this.certificate,
    required this.browser,
    String? host,
    this.websiteVerified = false,
  }) : host = host == null ? null : normalizeAutofillHost(host) {
    AutofillAssociation(
      package: package,
      certificate: certificate,
      browser: browser,
    );
    if (browser && host == null) throw const VaultDataException();
  }
  final String package, certificate;
  final String? host;
  final bool browser, websiteVerified;
  AutofillAssociation get association => AutofillAssociation(
    package: package,
    certificate: certificate,
    browser: browser,
  );
}

abstract final class AutofillMatcher {
  static bool eligible(VaultItem item) =>
      item.type == 'login' &&
      item.review == null &&
      (item.fields['password'] ?? '').isNotEmpty &&
      utf8.encode(item.fields['password']!).length <= 4096 &&
      utf8.encode(item.fields['username'] ?? '').length <= 4096;
  static bool hostMatches(VaultItem item, String host) {
    try {
      return normalizeAutofillHost(item.fields['website'] ?? '') == host ||
          (item.autofill?.additionalHosts.contains(host) ?? false);
    } catch (_) {
      return item.autofill?.additionalHosts.contains(host) ?? false;
    }
  }

  static bool canAssociate(VaultItem item, AutofillTarget target) =>
      eligible(item) &&
      (target.host == null ||
          (hostMatches(item, target.host!) &&
              (target.browser || target.websiteVerified)));
  static bool matches(VaultItem item, AutofillTarget target) =>
      canAssociate(item, target) &&
      (item.autofill?.associations.any(
            (v) =>
                v.package == target.package &&
                v.certificate == target.certificate &&
                v.browser == target.browser,
          ) ??
          false);
}
