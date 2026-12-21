import 'package:flutter_test/flutter_test.dart';
import 'package:tindify/features/receipt_scanning/domain/matching_thresholds.dart';
import 'package:tindify/features/receipt_scanning/domain/product_match.dart';
import 'package:tindify/features/receipt_scanning/domain/product_matcher.dart';
import 'package:tindify/features/receipt_scanning/domain/product_name_normalizer.dart';
import 'package:tindify/features/receipt_scanning/domain/review_reason.dart';

const _catalog = [
  MatchableProduct(id: 'nes25', name: 'Nescafe Classic 25g'),
  MatchableProduct(id: 'nes50', name: 'Nescafe Classic 50g'),
  MatchableProduct(id: 'nes3in1', name: 'Nescafe 3in1 Original 28g'),
  MatchableProduct(id: 'sardines', name: 'Ligo Sardines 155g', sku: 'LIGO-155'),
  MatchableProduct(
    id: 'coke',
    name: 'Coca-Cola 1.5L',
    barcodes: ['4801981116058'],
  ),
  MatchableProduct(id: 'canton', name: 'Lucky Me Pancit Canton Chilimansi 60g'),
  MatchableProduct(id: 'candy', name: 'Candy 72 pcs'),
  MatchableProduct(id: 'old', name: 'Old Biscuit 100g', archived: true),
  MatchableProduct(
    id: 'oldsku',
    name: 'Archived Soap 90g',
    sku: 'SOAP-90',
    archived: true,
  ),
];

ProductMatcher _matcher({
  List<MatchableProduct> products = _catalog,
  List<LearnedAlias> aliases = const [],
}) => ProductMatcher(products: products, aliases: aliases);

void main() {
  group('productNameTokens', () {
    test('unit spellings agree', () {
      for (final s in ['155G', '155 g', '155GM', '155 grams', '155-gr']) {
        expect(productNameTokens(s), ['155g'], reason: s);
      }
      for (final s in ['250ml', '250 ML', '250 mL', '250 mls']) {
        expect(productNameTokens(s), ['250ml'], reason: s);
      }
      for (final s in ['1L', '1 ltr', '1 liter', '1 Litre']) {
        expect(productNameTokens(s), ['1l'], reason: s);
      }
      for (final s in ['72s', '72 pcs', '72PC', '72 pieces']) {
        expect(productNameTokens(s), ['72pc'], reason: s);
      }
      expect(productNameTokens('2 kgs'), ['2kg']);
      expect(productNameTokens('6 PACKS'), ['6pk']);
    });

    test('case, punctuation, whitespace, numbers and diacritics', () {
      expect(
        normalizeProductName('  NESCAFÉ   Classic, 25G! '),
        'nescafe classic 25g',
      );
      expect(normalizeProductName('Coca-Cola 1.50 L'), 'coca cola 1.5l');
      expect(normalizeProductName('Rice 1,000 g'), 'rice 1000g');
      expect(normalizeProductName('Item 025g'), 'item 25g');
    });

    test('unit words are only rewritten after a number', () {
      expect(productNameTokens("Lady's Choice"), ['lady', 's', 'choice']);
      expect(productNameTokens('L Brand'), ['l', 'brand']);
    });

    test('measure tokens', () {
      expect(isMeasureToken('155g'), isTrue);
      expect(isMeasureToken('3in'), isFalse);
      expect(isNumberToken('1.5'), isTrue);
    });
  });

  group('alias', () {
    test('alias hit is automatic', () {
      final m = _matcher(
        aliases: const [
          LearnedAlias(descriptionKey: 'nsc clsc 25', productId: 'nes25'),
        ],
      );
      final r = m.match(description: 'NSC CLSC 25');
      expect(r.method, MatchMethod.alias);
      expect(r.productId, 'nes25');
      expect(r.packSize, 1);
      expect(r.needsConfirmation, isFalse);
      expect(r.reasons, isEmpty);
    });

    test('alias with pack size; key uses normalizeAliasKey', () {
      final m = _matcher(
        aliases: const [
          LearnedAlias(
            descriptionKey: 'candy case',
            productId: 'candy',
            packSize: 72,
          ),
        ],
      );
      final r = m.match(description: ' Candy-Case ');
      expect(r.method, MatchMethod.alias);
      expect(r.productId, 'candy');
      expect(r.packSize, 72);
    });

    test('alias wins over an exact name match', () {
      final m = _matcher(
        aliases: const [
          LearnedAlias(
            descriptionKey: 'nescafe classic 25g',
            productId: 'nes50',
            packSize: 2,
          ),
        ],
      );
      final r = m.match(description: 'Nescafe Classic 25g');
      expect(r.method, MatchMethod.alias);
      expect(r.productId, 'nes50');
    });

    test('alias to an archived product is ignored and reported', () {
      final m = _matcher(
        aliases: const [
          LearnedAlias(descriptionKey: 'nescafe classic 25g', productId: 'old'),
        ],
      );
      final r = m.match(description: 'Nescafe Classic 25g');
      expect(r.method, MatchMethod.exactName);
      expect(r.productId, 'nes25');
      expect(r.reasons, {ReviewReason.aliasProductArchived});
    });

    test('alias to a deleted product falls through to unmatched', () {
      final m = _matcher(
        aliases: const [
          LearnedAlias(descriptionKey: 'zzz qqq', productId: 'gone'),
        ],
      );
      final r = m.match(description: 'ZZZ QQQ');
      expect(r.method, MatchMethod.none);
      expect(r.productId, isNull);
      expect(r.reasons, {
        ReviewReason.unmatched,
        ReviewReason.aliasProductArchived,
      });
    });
  });

  group('codes', () {
    test('SKU from the code argument', () {
      final r = _matcher().match(description: 'whatever', code: 'ligo 155');
      expect(r.method, MatchMethod.sku);
      expect(r.productId, 'sardines');
      expect(r.needsConfirmation, isFalse);
    });

    test('barcode printed in the description', () {
      final r = _matcher().match(description: '4801981116058 COKE 1.5L');
      expect(r.method, MatchMethod.barcode);
      expect(r.productId, 'coke');
    });

    test('SKU printed in the description', () {
      final r = _matcher().match(description: 'LIGO-155 SARDINAS');
      expect(r.method, MatchMethod.sku);
      expect(r.productId, 'sardines');
    });

    test('archived product SKU is never matched', () {
      final r = _matcher().match(description: 'soap', code: 'SOAP-90');
      expect(r.method, isNot(MatchMethod.sku));
      expect(r.productId, isNot('oldsku'));
    });

    test('duplicate SKU makes the owner choose', () {
      final m = _matcher(
        products: const [
          MatchableProduct(id: 'a', name: 'Alpha', sku: 'X100'),
          MatchableProduct(id: 'b', name: 'Beta', sku: 'X100'),
        ],
      );
      final r = m.match(description: 'thing', code: 'X100');
      expect(r.method, MatchMethod.fuzzy);
      expect(r.reasons, {
        ReviewReason.fuzzyMatch,
        ReviewReason.multipleCandidates,
      });
      expect(r.candidates.map((c) => c.productId), ['a', 'b']);
    });
  });

  group('exact name', () {
    test('exact name is automatic', () {
      final r = _matcher().match(description: 'Nescafe Classic 25g');
      expect(r.method, MatchMethod.exactName);
      expect(r.productId, 'nes25');
      expect(r.needsConfirmation, isFalse);
    });

    test('normalized name: case, punctuation and unit spellings', () {
      expect(
        _matcher().match(description: 'NESCAFE CLASSIC 25 GRAMS').productId,
        'nes25',
      );
      expect(
        _matcher().match(description: 'LIGO SARDINES 155GM').method,
        MatchMethod.exactName,
      );
      expect(
        _matcher().match(description: 'COCA COLA 1.5 LTR').productId,
        'coke',
      );
      expect(_matcher().match(description: 'CANDY 72S').productId, 'candy');
    });

    test('several products with the same normalized name', () {
      final m = _matcher(
        products: const [
          MatchableProduct(id: 'b', name: 'Bear Brand 33g'),
          MatchableProduct(id: 'a', name: 'BEAR BRAND 33 G'),
        ],
      );
      final r = m.match(description: 'Bear Brand 33g');
      expect(r.method, MatchMethod.fuzzy);
      expect(r.needsConfirmation, isTrue);
      expect(r.reasons, contains(ReviewReason.multipleCandidates));
      expect(r.candidates.length, 2);
      expect(r.productId, r.candidates.first.productId);
    });
  });

  group('fuzzy', () {
    test('truncated POS description suggests the right size', () {
      final r = _matcher().match(description: 'NESC CLSC 25G');
      expect(r.method, MatchMethod.fuzzy);
      expect(r.productId, 'nes25');
      expect(r.needsConfirmation, isTrue);
      expect(r.reasons, {ReviewReason.fuzzyMatch});
      expect(r.candidates.first.productId, 'nes25');
      expect(r.candidates.map((c) => c.productId), isNot(contains('nes50')));
    });

    test('initialisms and abbreviations', () {
      final r = _matcher().match(description: 'LM PC CHILIMANSI 60G');
      expect(r.method, MatchMethod.fuzzy);
      expect(r.productId, 'canton');
    });

    test('OCR typo still suggests', () {
      final r = _matcher().match(description: 'LIGO SARDNES 155G');
      expect(r.method, MatchMethod.fuzzy);
      expect(r.productId, 'sardines');
    });

    test('multiple close candidates are flagged', () {
      final r = _matcher().match(description: 'NESCAFE CLASSIC');
      expect(r.method, MatchMethod.fuzzy);
      expect(r.reasons, {
        ReviewReason.fuzzyMatch,
        ReviewReason.multipleCandidates,
      });
      expect(r.candidates.take(2).map((c) => c.productId).toSet(), {
        'nes25',
        'nes50',
      });
      expect(r.productId, r.candidates.first.productId);
    });

    test('candidates are ranked best first and capped', () {
      final r = _matcher().match(description: 'NESCAFE CLASSIC');
      final scores = r.candidates.map((c) => c.score).toList();
      expect(scores, [...scores]..sort((a, b) => b.compareTo(a)));
      expect(
        r.candidates.length,
        lessThanOrEqualTo(MatchingThresholds.maxCandidates),
      );
      expect(
        r.candidates.every(
          (c) => c.score >= MatchingThresholds.fuzzySuggestionMinimum,
        ),
        isTrue,
      );
    });

    test('below-threshold candidate is not suggested', () {
      // Name abbreviations agree with Nescafe Classic 25g/50g but the size
      // does not, so they score between the near-match and suggestion bars.
      final r = _matcher().match(description: 'NESC CLSC 100G');
      expect(r.method, MatchMethod.none);
      expect(r.productId, isNull);
      expect(r.candidates, isEmpty);
      expect(r.reasons, {ReviewReason.unmatched});
      final near = _matcher().nearMatches('NESC CLSC 100G');
      expect(near.map((c) => c.productId), ['nes25', 'nes50']);
      expect(
        near.every((c) => c.score < MatchingThresholds.fuzzySuggestionMinimum),
        isTrue,
      );
    });

    test('only the size in common is not a suggestion', () {
      final r = _matcher().match(description: 'CORNED BEEF 155G');
      expect(r, same(ProductMatchResult.unmatched));
    });

    test('no match', () {
      final r = _matcher().match(description: 'DELIVERY FEE');
      expect(r, same(ProductMatchResult.unmatched));
      expect(_matcher().match(description: '  ').method, MatchMethod.none);
    });

    test('archived products are never suggested', () {
      final r = _matcher().match(description: 'OLD BISCUIT 100G');
      expect(r.method, MatchMethod.none);
      expect(r.candidates, isEmpty);
    });
  });

  group('nearMatches', () {
    test('lower threshold than suggestions, active only', () {
      final near = _matcher().nearMatches('Nescafe Gold 25g');
      expect(near.first.productId, 'nes25');
      expect(
        near.every((c) => c.score >= MatchingThresholds.nearMatchMinimum),
        isTrue,
      );
      expect(_matcher().nearMatches('Old Biscuit 100g'), isEmpty);
      expect(_matcher().nearMatches(''), isEmpty);
    });

    test('exact duplicate is the top near match', () {
      final near = _matcher().nearMatches('ligo sardines 155 g');
      expect(near.first.productId, 'sardines');
      expect(near.first.score, 1);
    });

    test('respects limit', () {
      expect(_matcher().nearMatches('Nescafe', limit: 1).length, 1);
    });
  });

  group('search', () {
    test('empty query lists active products alphabetically', () {
      final all = _matcher().search('');
      expect(all.map((c) => c.productName), [
        'Candy 72 pcs',
        'Coca-Cola 1.5L',
        'Ligo Sardines 155g',
        'Lucky Me Pancit Canton Chilimansi 60g',
        'Nescafe 3in1 Original 28g',
        'Nescafe Classic 25g',
        'Nescafe Classic 50g',
      ]);
      expect(_matcher().search('', limit: 2).length, 2);
    });

    test('prefix ranks above substring', () {
      final results = _matcher().search('can');
      expect(results.first.productId, 'candy');
      expect(results.map((c) => c.productId), contains('canton'));
    });

    test('typo still finds the product', () {
      final results = _matcher().search('sardnes');
      expect(results.first.productId, 'sardines');
    });

    test('SKU and barcode', () {
      expect(_matcher().search('LIGO-155').first.productId, 'sardines');
      expect(_matcher().search('4801981116058').first.productId, 'coke');
    });

    test('archived products are never searched', () {
      expect(_matcher().search('biscuit'), isEmpty);
      expect(_matcher().search('SOAP-90'), isEmpty);
    });
  });
}
