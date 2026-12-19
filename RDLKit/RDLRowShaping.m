/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLLayoutEngine.h"
#import "RDLReport.h"
#import "RDLExpression.h"
#import <math.h>
#import "RDLTextAttributes.h"
#import "RDLMarkup.h"
#import "RDLCode.h"
#import "RDLParameterValues.h"
#import "RDLDataProvider.h"
#import "RDLLayoutInternal.h"

static double RDLAsN(id v) {
  if ([v isKindOfClass:[RDLNumber class]])
    return [(RDLNumber *)v doubleValue];
  if ([v isKindOfClass:[NSNumber class]])
    return [v doubleValue];
  if ([v isKindOfClass:[NSString class]])
    return [(NSString *)v doubleValue];
  return 0;
}

static NSComparisonResult RDLCmp(id a, id b, RDLTextComparer *text) {
  // A date against anything compares as a date, read in the POSIX locale, not as strings.
  if ([a isKindOfClass:[NSDate class]] || [b isKindOfClass:[NSDate class]]) {
    NSDate *da = RDLDateFromValue(a);
    NSDate *db = RDLDateFromValue(b);
    if (da != nil && db != nil)
      return [da compare:db];
  }
  // Two numbers exactly, in the wider of their types; a number and anything else as Doubles.
  RDLNumber *x = [RDLNumber numberFromValue:a], *y = [RDLNumber numberFromValue:b];
  if (x && y)
    return [x compare:y];
  BOOL numeric = x || y || [a isKindOfClass:[NSNumber class]] || [b isKindOfClass:[NSNumber class]];
  if (numeric) {
    double d = RDLAsN(a) - RDLAsN(b);
    if (d < 0)
      return NSOrderedAscending;
    if (d > 0)
      return NSOrderedDescending;
    return NSOrderedSame;
  }
  return [text compare:RDLAsStr(a) to:RDLAsStr(b)];
}

static BOOL RDLPassesFilter(id row, RDLFilter *f, RDLEvalScope *scope, RDLTextComparer *text) {
  id left = RDLEvalRow(f.expression, row, scope);
  RDLFilterOperator op = f.oper != RDLFilterOperatorUnspecified ? f.oper : RDLFilterOperatorEqual;
  id right = [f.values count] ? RDLEvalRow(f.values[0], row, scope) : @"";
  if (op == RDLFilterOperatorEqual)
    return RDLCmp(left, right, text) == NSOrderedSame;
  if (op == RDLFilterOperatorNotEqual)
    return RDLCmp(left, right, text) != NSOrderedSame;
  if (op == RDLFilterOperatorGreaterThan)
    return RDLCmp(left, right, text) == NSOrderedDescending;
  if (op == RDLFilterOperatorGreaterThanOrEqual)
    return RDLCmp(left, right, text) != NSOrderedAscending;
  if (op == RDLFilterOperatorLessThan)
    return RDLCmp(left, right, text) == NSOrderedAscending;
  if (op == RDLFilterOperatorLessThanOrEqual)
    return RDLCmp(left, right, text) != NSOrderedDescending;
  if (op == RDLFilterOperatorContains)
    return [text text:RDLAsStr(left) contains:RDLAsStr(right)];
  // Case-insensitive unless the dataset's CaseSensitivity says otherwise.
  if (op == RDLFilterOperatorLike)
    return RDLTextMatchesLikePattern(RDLAsStr(left), RDLAsStr(right), [text ignoresCase]);
  if (op == RDLFilterOperatorBetween) {
    id hi = [f.values count] > 1 ? RDLEvalRow(f.values[1], row, scope) : right;
    return RDLCmp(left, right, text) != NSOrderedAscending && RDLCmp(left, hi, text) != NSOrderedDescending;
  }
  if (op == RDLFilterOperatorIn) {
    // A list counts as all its members: how a multi-value parameter filters with In.
    for (RDLValue *v in f.values) {
      id candidate = RDLEvalRow(v, row, scope);
      if ([candidate isKindOfClass:[NSArray class]]) {
        for (id one in (NSArray *)candidate)
          if (RDLCmp(left, one, text) == NSOrderedSame)
            return YES;
        continue;
      }
      if (RDLCmp(left, candidate, text) == NSOrderedSame)
        return YES;
    }
    return NO;
  }
  return YES;
}

// Ranking filters depend on the whole set, so they run after the per-row filters.
static BOOL RDLIsRankingFilter(RDLFilterOperator op) {
  return op == RDLFilterOperatorTopN || op == RDLFilterOperatorBottomN ||
         op == RDLFilterOperatorTopPercent || op == RDLFilterOperatorBottomPercent;
}

// Filtering does not reorder; the ranking only chooses.
static NSArray *RDLApplyRankingFilter(NSArray *rows, RDLFilter *f, RDLEvalScope *scope) {
  NSUInteger total = [rows count];
  if (total == 0)
    return rows;

  // Evaluated once for the whole set, in the first row's scope.
  double amount = [f.values count]
                      ? RDLAsN(RDLEvalRow(f.values[0], [rows firstObject], scope))
                      : 0;
  BOOL percent = f.oper == RDLFilterOperatorTopPercent ||
                 f.oper == RDLFilterOperatorBottomPercent;
  // A partial row counts: 10% of fifteen rows is two.
  double wanted = percent ? ceil((double)total * amount / 100.0) : floor(amount);
  if (wanted <= 0)
    return @[];
  if (wanted >= (double)total)
    return rows;
  NSUInteger keep = (NSUInteger)wanted;
  RDLTextComparer *text = [RDLTextComparer comparerInScope:scope];

  NSMutableArray *ranks = [NSMutableArray arrayWithCapacity:total];
  for (id row in rows)
    [ranks addObject:RDLEvalRow(f.expression, row, scope) ?: [NSNull null]];

  BOOL fromTop = f.oper == RDLFilterOperatorTopN || f.oper == RDLFilterOperatorTopPercent;
  NSMutableArray<NSNumber *> *order = [NSMutableArray arrayWithCapacity:total];
  for (NSUInteger i = 0; i < total; i++)
    [order addObject:@(i)];
  NSArray<NSNumber *> *ranked = [order sortedArrayUsingComparator:^NSComparisonResult(NSNumber *a,
                                                                                       NSNumber *b) {
    NSUInteger i = [a unsignedIntegerValue], j = [b unsignedIntegerValue];
    NSComparisonResult c = RDLCmp(ranks[i], ranks[j], text);
    if (fromTop)
      c = c == NSOrderedAscending ? NSOrderedDescending
                                  : (c == NSOrderedDescending ? NSOrderedAscending : NSOrderedSame);
    // Ties go to the earlier row, so renders are deterministic.
    if (c == NSOrderedSame)
      return i < j ? NSOrderedAscending : NSOrderedDescending;
    return c;
  }];

  NSMutableIndexSet *kept = [NSMutableIndexSet indexSet];
  for (NSUInteger i = 0; i < keep; i++)
    [kept addIndex:[ranked[i] unsignedIntegerValue]];
  // -objectsAtIndexes: answers in index order, which is the arrival order.
  return [rows objectsAtIndexes:kept];
}

NSArray *RDLApplyFilters(NSArray *rows, NSArray<RDLFilter *> *filters, RDLEvalScope *scope) {
  if ([filters count] == 0)
    return rows;
  RDLTextComparer *text = [RDLTextComparer comparerInScope:scope];
  NSMutableArray *out = [NSMutableArray array];
  for (id row in rows) {
    BOOL ok = YES;
    for (RDLFilter *f in filters) {
      if (RDLIsRankingFilter(f.oper))
        continue;  // decided below, over the whole set
      if (!RDLPassesFilter(row, f, scope, text)) {
        ok = NO;
        break;
      }
    }
    if (ok)
      [out addObject:row];
  }

  // In the order the report wrote them.
  NSArray *result = out;
  for (RDLFilter *f in filters)
    if (RDLIsRankingFilter(f.oper))
      result = RDLApplyRankingFilter(result, f, scope);
  return result;
}

// Stable. First keys are worked out once before sorting; later keys only for ties, and kept, since Code calls may be slow or counted.
static NSArray *RDLSortedByKeys(NSArray *items, NSArray<RDLSortExpression *> *sorts, RDLEvalScope *scope,
                                id (^keyOf)(id item, RDLValue *expression)) {
  RDLTextComparer *text = [RDLTextComparer comparerInScope:scope];
  static id notYet;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    notYet = [[NSObject alloc] init];
  });
  NSMutableArray *keyed = [NSMutableArray arrayWithCapacity:[items count]];
  for (id item in items) {
    NSMutableArray *keys = [NSMutableArray arrayWithCapacity:[sorts count]];
    for (NSUInteger i = 0; i < [sorts count]; i++)
      [keys addObject:i == 0 ? (keyOf(item, sorts[0].expression) ?: [NSNull null]) : notYet];
    [keyed addObject:@[ item, keys ]];
  }
  id (^keyAt)(NSArray *, NSUInteger) = ^id(NSArray *pair, NSUInteger i) {
    NSMutableArray *keys = pair[1];
    if (keys[i] == notYet)
      keys[i] = keyOf(pair[0], sorts[i].expression) ?: [NSNull null];
    return keys[i] == [NSNull null] ? nil : keys[i];
  };
  NSArray *sorted = [keyed sortedArrayWithOptions:NSSortStable
                                  usingComparator:^NSComparisonResult(NSArray *a, NSArray *b) {
                                    for (NSUInteger i = 0; i < [sorts count]; i++) {
                                      NSComparisonResult c = RDLCmp(keyAt(a, i), keyAt(b, i), text);
                                      if (sorts[i].direction == RDLSortDirectionDescending)
                                        c = (NSComparisonResult)(-c);
                                      if (c != NSOrderedSame)
                                        return c;
                                    }
                                    return NSOrderedSame;
                                  }];
  NSMutableArray *out = [NSMutableArray arrayWithCapacity:[items count]];
  for (NSArray *pair in sorted)
    [out addObject:pair[0]];
  return out;
}

NSArray *RDLApplySort(NSArray *rows, NSArray<RDLSortExpression *> *sorts, RDLEvalScope *scope) {
  if ([sorts count] == 0)
    return rows;
  return RDLSortedByKeys(rows, sorts, scope, ^id(id row, RDLValue *expression) {
    return RDLEvalRow(expression, row, scope);
  });
}

// Texts that compare the same are one group; Nothing is a group apart from "".
NSString *RDLGroupKeyOf(id value, RDLTextComparer *text) {
  return value == nil || value == [NSNull null] ? @"\x1e" : [text keyOf:RDLAsStr(value)];
}

static NSArray *RDLPartition(NSArray *rows, NSArray<RDLValue *> *exprs, RDLEvalScope *scope) {
  NSMutableArray *order = [NSMutableArray array];
  NSMutableDictionary *map = [NSMutableDictionary dictionary];
  RDLTextComparer *text = [RDLTextComparer comparerInScope:scope];
  for (id row in rows) {
    NSMutableString *key = [NSMutableString string];
    for (RDLValue *e in exprs) {
      [key appendString:RDLGroupKeyOf(RDLEvalRow(e, row, scope), text)];
      [key appendString:@"\x1f"];
    }
    NSMutableArray *bucket = map[key];
    if (bucket == nil) {
      bucket = [NSMutableArray array];
      map[key] = bucket;
      [order addObject:key];
    }
    [bucket addObject:row];
  }
  NSMutableArray *out = [NSMutableArray array];
  for (NSString *k in order)
    [out addObject:map[k]];
  return out;
}

// A Boolean, or the text "true" a literal leaves behind.
BOOL RDLIsTrue(id v) {
  if ([v isKindOfClass:[RDLNumber class]])
    return ![(RDLNumber *)v isZero];
  if ([v isKindOfClass:[NSNumber class]])
    return [v boolValue];
  return [RDLAsStr(v) caseInsensitiveCompare:@"true"] == NSOrderedSame;
}

// So an aggregate in a group's sort, filter or Hidden means that group's total, as in its cells.
static id RDLInGroupScope(NSArray *rows, NSString *groupName, RDLEvalScope *scope,
                          id (^body)(RDLEvalScope *)) {
  if (scope == nil)
    return body(nil);
  return body([scope scopeBy:^(RDLEvalScope *in) {
    in.groupRows = rows;
    if ([groupName length]) {
      NSMutableDictionary *named = [scope.groupRowsByName mutableCopy] ?: [NSMutableDictionary dictionary];
      named[groupName] = rows;
      in.groupRowsByName = named;
    }
  }]);
}

NSDictionary<NSString *, id> *RDLEvaluateVariables(NSArray<RDLVariable *> *variables,
                                                         NSDictionary<NSString *, id> *outer,
                                                         RDLEvalScope *scope);

// Worked out once against the instance's first row, its rows being what an aggregate reads.
NSDictionary<NSString *, id> *RDLGroupVariables(RDLTablixMember *m, NSArray *part,
                                                      NSDictionary<NSString *, id> *outer,
                                                      RDLEvalScope *scope) {
  if ([m.variables count] == 0 || scope == nil)
    return outer;
  return RDLInGroupScope(part, m.groupName, scope, ^id(RDLEvalScope *groupScope) {
    RDLEvalScope *atFirst = [groupScope scopeBy:^(RDLEvalScope *in) { in.row = [part firstObject]; }];
    return RDLEvaluateVariables(m.variables, outer, atFirst);
  });
}

static id RDLEvalInGroup(RDLValue *value, NSArray *rows, NSString *groupName, RDLEvalScope *scope) {
  return RDLInGroupScope(rows, groupName, scope, ^id(RDLEvalScope *groupScope) {
    return RDLEvalRow(value, [rows firstObject], groupScope);
  });
}

// With no scope (a preview with nothing bound), an expression leaves it visible.
BOOL RDLIsHiddenInGroup(RDLValue *hidden, NSArray *rows, NSString *groupName,
                               RDLEvalScope *scope) {
  if (hidden == nil)
    return NO;
  if (![hidden isExpression])
    return [hidden evaluateBoolInScope:nil];
  if (scope == nil)
    return NO;
  return RDLIsTrue(RDLEvalInGroup(hidden, rows, groupName, scope));
}

// Instances left with no rows after filtering are dropped.
NSArray<NSArray *> *RDLGroupInstances(RDLTablixMember *m, NSArray *rows, RDLEvalScope *scope) {
  NSMutableArray *kept = [NSMutableArray array];
  for (NSArray *part in RDLPartition(rows, m.groupExpressions, scope)) {
    NSArray *filtered = RDLInGroupScope(part, m.groupName, scope, ^id(RDLEvalScope *groupScope) {
      return RDLApplyFilters(part, m.filters, groupScope);
    });
    if ([filtered count])
      [kept addObject:filtered];
  }
  return kept;
}

// Stable; each key worked out once, in its instance's scope.
NSArray *RDLSortParts(NSArray *parts, NSArray<RDLSortExpression *> *sorts, NSString *groupName,
                             RDLEvalScope *scope) {
  if ([sorts count] == 0 || [parts count] < 2)
    return parts;
  return RDLSortedByKeys(parts, sorts, scope, ^id(NSArray *part, RDLValue *expression) {
    return RDLEvalInGroup(expression, part, groupName, scope);
  });
}

NSMapTable *RDLApplyDataSetFilters(RDLReport *report, RDLEvalScope *scope) {
  NSMapTable *saved = [NSMapTable strongToStrongObjectsMapTable];
  for (RDLDataSet *ds in report.dataSets) {
    if ([ds.filters count] == 0 || [ds.rows count] == 0)
      continue;
    RDLDataSet *was = scope.dataSet;
    scope.dataSet = ds;
    [saved setObject:ds.rows forKey:ds];
    ds.rows = RDLApplyFilters(ds.rows, ds.filters, scope);
    scope.dataSet = was;
  }
  return saved;
}

void RDLRestoreDataSetRows(NSMapTable *saved) {
  for (RDLDataSet *ds in saved)
    ds.rows = [saved objectForKey:ds];
}

// Each variable can read the ones before it.
NSDictionary<NSString *, id> *RDLEvaluateVariables(NSArray<RDLVariable *> *variables,
                                                         NSDictionary<NSString *, id> *outer,
                                                         RDLEvalScope *scope) {
  if ([variables count] == 0 || scope == nil)
    return outer;
  NSMutableDictionary *values = [outer mutableCopy] ?: [NSMutableDictionary dictionary];
  // The caller's own variables are left as they were.
  RDLEvalScope *each = [scope scopeBy:nil];
  for (RDLVariable *var in variables) {
    if ([var.name length] == 0)
      continue;
    each.variableValues = values;
    values[var.name] = [var.value evaluateInScope:each] ?: [NSNull null];
  }
  return values;
}
