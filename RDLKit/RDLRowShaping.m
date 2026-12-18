/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Rows filtered, sorted and grouped the way a dataset, a region or a group
// asks, and the variables worked out over them.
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
  // A date against anything is compared as a date. It used to fall through to
  // the string comparison below, which puts "Sep 7, 2026" before "Oct 1, 2026"
  // because S comes before O -- wrong for a filter and wrong for a sort, and
  // silently so. The text is read in the POSIX locale, so "2026-09-07" means
  // the same thing on every machine.
  if ([a isKindOfClass:[NSDate class]] || [b isKindOfClass:[NSDate class]]) {
    NSDate *da = RDLDateFromValue(a);
    NSDate *db = RDLDateFromValue(b);
    if (da != nil && db != nil)
      return [da compare:db];
  }
  // Two numbers exactly, in the wider of their types; a number and anything
  // else as Doubles.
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
  // VB's pattern language, ignoring case unless the dataset's CaseSensitivity
  // says otherwise.
  if (op == RDLFilterOperatorLike)
    return RDLTextMatchesLikePattern(RDLAsStr(left), RDLAsStr(right), [text ignoresCase]);
  if (op == RDLFilterOperatorBetween) {
    id hi = [f.values count] > 1 ? RDLEvalRow(f.values[1], row, scope) : right;
    return RDLCmp(left, right, text) != NSOrderedAscending && RDLCmp(left, hi, text) != NSOrderedDescending;
  }
  if (op == RDLFilterOperatorIn) {
    // A value that evaluates to a list counts as all of its members. That is
    // how a multi-value parameter filters -- In with [@Categories] means "one
    // of the categories chosen", and the parameter arrives here as an array,
    // which compared whole never equals anything.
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

// TopN, BottomN, TopPercent and BottomPercent cannot be decided a row at a
// time: which rows they keep depends on how the rest of the set ranks. So they
// are separated from the rest and applied afterwards, over what the per-row
// filters left.
static BOOL RDLIsRankingFilter(RDLFilterOperator op) {
  return op == RDLFilterOperatorTopN || op == RDLFilterOperatorBottomN ||
         op == RDLFilterOperatorTopPercent || op == RDLFilterOperatorBottomPercent;
}

// The rows this filter keeps, in the order they arrived. Filtering selects; it
// does not reorder -- that is what SortExpressions are for -- so the ranking is
// used to choose and then thrown away.
static NSArray *RDLApplyRankingFilter(NSArray *rows, RDLFilter *f, RDLEvalScope *scope) {
  NSUInteger total = [rows count];
  if (total == 0)
    return rows;

  // The count, or the percentage, is one value for the whole set rather than
  // one per row, so it is evaluated once, in the scope the first row gives it.
  double amount = [f.values count]
                      ? RDLAsN(RDLEvalRow(f.values[0], [rows firstObject], scope))
                      : 0;
  BOOL percent = f.oper == RDLFilterOperatorTopPercent ||
                 f.oper == RDLFilterOperatorBottomPercent;
  // A percentage that does not divide evenly keeps the row it lands in: 10% of
  // fifteen rows is two, not one and a half.
  double wanted = percent ? ceil((double)total * amount / 100.0) : floor(amount);
  if (wanted <= 0)
    return @[];
  if (wanted >= (double)total)
    return rows;
  NSUInteger keep = (NSUInteger)wanted;
  RDLTextComparer *text = [RDLTextComparer comparerInScope:scope];

  // Evaluated once per row, not once per comparison.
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
    // Ties go to the earlier row, so the same report renders the same way
    // twice: nothing above says which of two equal rows is the higher.
    if (c == NSOrderedSame)
      return i < j ? NSOrderedAscending : NSOrderedDescending;
    return c;
  }];

  NSMutableIndexSet *kept = [NSMutableIndexSet indexSet];
  for (NSUInteger i = 0; i < keep; i++)
    [kept addIndex:[ranked[i] unsignedIntegerValue]];
  // -objectsAtIndexes: answers in index order, which is the order they came in.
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

  // Then the ranking ones, in the order the report wrote them: "top 10 by
  // amount, then bottom 3 of those by date" is two filters and means what it
  // says.
  NSArray *result = out;
  for (RDLFilter *f in filters)
    if (RDLIsRankingFilter(f.oper))
      result = RDLApplyRankingFilter(result, f, scope);
  return result;
}

// `items` in SortExpressions order; items with equal keys keep the order they
// came in. Each item's first key is worked out once before sorting -- in the
// comparator it was worked out about 2 log n times an item, and one such as
// CDate(Fields!Date.Value) reads a date from text each time. A later key is
// worked out only for an item that ties with another on the keys before it,
// as it always was, and kept once it is: one that calls into the report's
// Code may be slow or count its calls.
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

// A group's value as a key: its text as the dataset compares it, so texts that
// compare the same are one group, or a mark of its own for Nothing, which is a
// group apart from "".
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

// What an evaluated Hidden or Disabled says: a Boolean, or the text "true" a
// literal leaves behind.
BOOL RDLIsTrue(id v) {
  if ([v isKindOfClass:[RDLNumber class]])
    return ![(RDLNumber *)v isZero];
  if ([v isKindOfClass:[NSNumber class]])
    return [v boolValue];
  return [RDLAsStr(v) caseInsensitiveCompare:@"true"] == NSOrderedSame;
}

// Runs `body` with one group instance as the scope an aggregate reads: its rows
// as the innermost group, and under the group's name for an aggregate that
// names it. What makes Sum(Fields!Amount.Value) in a group's sort, filter or
// Hidden that group's total -- the same thing it means in the group's cells --
// rather than the whole dataset's.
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

// A group's Variables for one instance of it: worked out once, against the
// instance's first row and with its rows as what an aggregate reads, on top of
// the variables of the groups around it and of the report.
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

// Visibility/Hidden for one instance of a member: a group instance, a detail
// row, or a static member within the group around it. With no scope -- a
// preview with nothing bound -- an expression leaves it visible, as
// RDLIsHiddenExpr does.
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

// The instances of a group: the rows partitioned by its group expressions, each
// instance filtered in its own scope, and those left with no rows dropped.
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

// Group instances in SortExpressions order. Each key is worked out once, in its
// instance's scope, and instances with equal keys keep the order they came in.
NSArray *RDLSortParts(NSArray *parts, NSArray<RDLSortExpression *> *sorts, NSString *groupName,
                             RDLEvalScope *scope) {
  if ([sorts count] == 0 || [parts count] < 2)
    return parts;
  return RDLSortedByKeys(parts, sorts, scope, ^id(NSArray *part, RDLValue *expression) {
    return RDLEvalInGroup(expression, part, groupName, scope);
  });
}

// HideIfNoRows on a static member -- a header, a total -- means "not when the
// groups beside me have nothing to show". Beside no group at all, it is the
// rows themselves that count.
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

// The scope a subreport's contents are evaluated in. A subreport is a report:
// it sees its own datasets and its own parameters, and nothing of the row it
// was placed in -- what crosses the boundary is exactly the values the
// Subreport element hands over, which is what makes the pair master and
// detail. Globals about the page carry through, because the page is the
// parent's.
// Works out a list of Variables in `scope`, in order, each able to read the
// ones before it, on top of the values already in scope.
NSDictionary<NSString *, id> *RDLEvaluateVariables(NSArray<RDLVariable *> *variables,
                                                         NSDictionary<NSString *, id> *outer,
                                                         RDLEvalScope *scope) {
  if ([variables count] == 0 || scope == nil)
    return outer;
  NSMutableDictionary *values = [outer mutableCopy] ?: [NSMutableDictionary dictionary];
  // One scope for the walk: each variable sees the ones worked out before it,
  // and the caller's own variables are left as they were.
  RDLEvalScope *each = [scope scopeBy:nil];
  for (RDLVariable *var in variables) {
    if ([var.name length] == 0)
      continue;
    each.variableValues = values;
    values[var.name] = [var.value evaluateInScope:each] ?: [NSNull null];
  }
  return values;
}
