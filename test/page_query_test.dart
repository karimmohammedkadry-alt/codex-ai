import 'package:codex_system/core/data/page_query.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PageQuery', () {
    test('uses safe defaults and zero-based offsets', () {
      final query = PageQuery();
      expect(query.page, 0);
      expect(query.pageSize, 25);
      expect(query.offset, 0);
      expect(query.endExclusive, 25);
      expect(query.sortDirection, SortDirection.descending);
    });

    test('calculates offsets for later pages', () {
      final query = PageQuery(page: 3, pageSize: 20, sortBy: 'created_at');
      expect(query.offset, 60);
      expect(query.endExclusive, 80);
      expect(query.sortBy, 'created_at');
    });

    test('rejects negative page indexes', () {
      expect(() => PageQuery(page: -1), throwsArgumentError);
    });

    test('rejects page sizes outside the bounded range', () {
      expect(() => PageQuery(pageSize: 0), throwsArgumentError);
      expect(() => PageQuery(pageSize: 101), throwsArgumentError);
    });

    test('rejects unsafe sort expressions', () {
      expect(() => PageQuery(sortBy: 'created_at desc'), throwsArgumentError);
      expect(() => PageQuery(sortBy: 'id;delete'), throwsArgumentError);
    });

    test('normalizes empty sort field to null', () {
      expect(PageQuery(sortBy: '  ').sortBy, isNull);
    });
  });

  group('PageResult', () {
    test('calculates page count and navigation flags', () {
      final first = PageResult<int>(
        query: PageQuery(pageSize: 10),
        items: List.generate(10, (index) => index),
        totalCount: 21,
      );
      expect(first.pageCount, 3);
      expect(first.hasPreviousPage, isFalse);
      expect(first.hasNextPage, isTrue);

      final last = PageResult<int>(
        query: PageQuery(page: 2, pageSize: 10),
        items: [20],
        totalCount: 21,
      );
      expect(last.hasPreviousPage, isTrue);
      expect(last.hasNextPage, isFalse);
    });

    test('supports empty result sets', () {
      final result = PageResult<String>(
        query: PageQuery(),
        items: const [],
        totalCount: 0,
      );
      expect(result.pageCount, 0);
      expect(result.hasNextPage, isFalse);
      expect(result.hasPreviousPage, isFalse);
    });

    test('copies items into an immutable list', () {
      final source = [1, 2];
      final result = PageResult<int>(
        query: PageQuery(),
        items: source,
        totalCount: 2,
      );
      source.add(3);
      expect(result.items, [1, 2]);
      expect(() => result.items.add(4), throwsUnsupportedError);
    });

    test('rejects invalid totals and oversized pages', () {
      expect(
        () => PageResult<int>(query: PageQuery(), items: const [], totalCount: -1),
        throwsArgumentError,
      );
      expect(
        () => PageResult<int>(
          query: PageQuery(pageSize: 1),
          items: [1, 2],
          totalCount: 2,
        ),
        throwsArgumentError,
      );
    });
  });
}
