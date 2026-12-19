import 'package:uuid/uuid.dart';

/// Application-generated UUIDv7 primary keys (ADR-0002).
abstract interface class IdGenerator {
  String next();
}

class UuidV7Generator implements IdGenerator {
  static const _uuid = Uuid();
  const UuidV7Generator();

  @override
  String next() => _uuid.v7();
}
