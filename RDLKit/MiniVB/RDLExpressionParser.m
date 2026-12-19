/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLExpressionInternal.h"
#import "RDLExpressionCatalog.h"
#import "RDLCompatibility.h"
#import "RDLReport.h"
#import <math.h>

#pragma mark - Token / AST

@implementation RDLTok
@end

@implementation RDLExprToken
@end

// A name is a function when the catalogue has it, and a reference head when "!" follows, which tells Fields!Amount from a variable named Fields.
static RDLExprTokenKind RDLKindOfToken(RDLTok *t, RDLTok *next) {
  if (t.kind != RDLExprTokenKindIdentifier)
    return t.kind;

  static NSSet *collections;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    collections = [NSSet setWithArray:@[ @"fields", @"parameters", @"globals",
                                         @"reportitems", @"variables", @"recursive" ]];
  });
  if ([collections containsObject:[t.s lowercaseString]] &&
      next.kind == RDLExprTokenKindPunctuation && [next.s isEqualToString:@"!"])
    return RDLExprTokenKindReference;
  if ([RDLExpressionCatalog functionNamed:t.s] != nil)
    return RDLExprTokenKindFunction;
  return RDLExprTokenKindIdentifier;
}

@implementation RDLExprNode {
  // Memoised key resolution for the last row's class: dataset rows are homogeneous. Keyed by the key asked for, since a node may be read in several datasets.
  Class _memoClass;
  NSString *_memoFor;
  NSString *_memoKey;
}

- (instancetype)init {
  self = [super init];
  if (self)
    _args = [NSMutableArray array];
  return self;
}

// `key` is the field's DataField.
- (id)valueFromRow:(id)row key:(NSString *)key {
  if (row == nil || [key length] == 0)
    return nil;
  Class cls = [row class];
  if (cls != _memoClass || ![key isEqualToString:_memoFor]) {
    _memoKey = RDLResolveRowKey(row, key);
    _memoClass = cls;
    _memoFor = [key copy];
  }
  // An object's class says which keys it answers to; a dictionary's does not.
  BOOL dictionary = [row isKindOfClass:[NSDictionary class]];
  if (_memoKey == nil && !dictionary)
    return nil;
  id v = RDLFetchRowKey(row, _memoKey);
  // Dictionaries of one class may differ in keys, so a miss resolves again rather than reporting the field absent.
  if (v == nil && dictionary) {
    NSString *fresh = RDLResolveRowKey(row, key);
    if (fresh != nil && ![fresh isEqualToString:_memoKey]) {
      _memoKey = fresh;
      v = RDLFetchRowKey(row, fresh);
    }
  }
  return v;
}
@end

static void RDLTokAppend(NSMutableArray *out, RDLTok *t, NSString *src, NSUInteger start,
                          NSUInteger end, NSUInteger *lastEnd) {
  t.leading = [src substringWithRange:NSMakeRange(*lastEnd, start - *lastEnd)];
  t.text = [src substringWithRange:NSMakeRange(start, end - start)];
  // Counting breaks in the trivia before it.
  NSUInteger line = 1;
  for (NSUInteger i = 0; i < start; i++)
    if ([src characterAtIndex:i] == '\n')
      line += 1;
  t.line = line;
  *lastEnd = end;
  [out addObject:t];
}

RDLTok *RDLCodeMakeToken(RDLExprTokenKind kind, NSString *text) {
  RDLTok *t = [[RDLTok alloc] init];
  t.kind = kind;
  t.s = text;
  t.text = text;
  t.leading = @" ";
  return t;
}

static RDLTok *RDLMkTok(RDLExprTokenKind kind, NSString *s, id value) {
  RDLTok *t = [[RDLTok alloc] init];
  t.kind = kind;
  t.s = s;
  t.value = value;
  return t;
}

static RDLExprNode *RDLLit(id v) {
  RDLExprNode *a = [[RDLExprNode alloc] init];
  a.kind = RDLExprNodeKindLiteral;
  a.value = v;
  return a;
}

NSString *RDLStringFromExprOperator(RDLExprOperator op) {
  switch (op) {
  case RDLExprOperatorAdd: return @"+";
  case RDLExprOperatorSubtract: return @"-";
  case RDLExprOperatorMultiply: return @"*";
  case RDLExprOperatorDivide: return @"/";
  case RDLExprOperatorIntegerDivide: return @"\\";
  case RDLExprOperatorModulo: return @"Mod";
  case RDLExprOperatorPower: return @"^";
  case RDLExprOperatorNegate: return @"-";
  case RDLExprOperatorConcat: return @"&";
  case RDLExprOperatorEqual: return @"=";
  case RDLExprOperatorNotEqual: return @"<>";
  case RDLExprOperatorLess: return @"<";
  case RDLExprOperatorGreater: return @">";
  case RDLExprOperatorLessOrEqual: return @"<=";
  case RDLExprOperatorGreaterOrEqual: return @">=";
  case RDLExprOperatorLike: return @"Like";
  case RDLExprOperatorIs: return @"Is";
  case RDLExprOperatorIsNot: return @"IsNot";
  case RDLExprOperatorAnd: return @"And";
  case RDLExprOperatorOr: return @"Or";
  case RDLExprOperatorXor: return @"Xor";
  case RDLExprOperatorNot: return @"Not";
  case RDLExprOperatorAndAlso: return @"AndAlso";
  case RDLExprOperatorOrElse: return @"OrElse";
  case RDLExprOperatorNone: break;
  }
  return @"?";
}

static RDLExprNode *RDLOp(RDLExprOperator op, RDLExprNode *l, RDLExprNode *r) {
  RDLExprNode *a = [[RDLExprNode alloc] init];
  a.kind = RDLExprNodeKindOperator;
  a.op = op;
  if (l)
    [a.args addObject:l];
  if (r)
    [a.args addObject:r];
  return a;
}

// `outTrailing` receives the whitespace or comment after the last token.
#pragma mark - Literals

NSLocale *RDLPOSIXLocale(void) {
  return [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
}

// Only RDLDateInPOSIXPattern has it, so nobody can set it up differently. Kept per thread and default time zone: setting up ICU formatters is costly.
static NSDateFormatter *RDLPOSIXDateFormatter(NSString *pattern, RDLDateReading reading) {
  NSMutableDictionary *thread = [[NSThread currentThread] threadDictionary];
  NSMutableDictionary<NSString *, NSDateFormatter *> *kept = thread[@"RDLPOSIXDateFormatters"];
  if (kept == nil) {
    kept = [NSMutableDictionary dictionary];
    thread[@"RDLPOSIXDateFormatters"] = kept;
  }
  NSString *key = [NSString stringWithFormat:@"%@\x1f%lu\x1f%@", [[NSTimeZone defaultTimeZone] name],
                                             (unsigned long)reading, pattern];
  NSDateFormatter *f = kept[key];
  if (f == nil) {
    f = [[NSDateFormatter alloc] init];
    if (reading & RDLDateReadingBehavior10_4)
      [f setFormatterBehavior:NSDateFormatterBehavior10_4];
    f.locale = RDLPOSIXLocale();
    if (reading & RDLDateReadingStrict)
      f.lenient = NO;
    f.dateFormat = pattern;
    kept[key] = f;
  }
  return f;
}

NSDate *RDLDateInPOSIXPattern(NSString *text, NSString *pattern, RDLDateReading reading) {
  return [RDLPOSIXDateFormatter(pattern, reading) dateFromString:text];
}

static BOOL RDLIsNameCharacter(unichar c) {
  return c == '_' || [[NSCharacterSet alphanumericCharacterSet] characterIsMember:c];
}

// Upper-cased.
static NSString *RDLLexTypeCharacter(NSString *src, NSUInteger *i) {
  NSUInteger n = src.length;
  if (*i + 2 <= n) {
    NSString *two = [[src substringWithRange:NSMakeRange(*i, 2)] uppercaseString];
    if ([@[ @"US", @"UI", @"UL" ] containsObject:two] &&
        !(*i + 2 < n && RDLIsNameCharacter([src characterAtIndex:*i + 2]))) {
      *i += 2;
      return two;
    }
  }
  if (*i >= n)
    return nil;
  NSString *one = [[src substringWithRange:NSMakeRange(*i, 1)] uppercaseString];
  BOOL letter = [@[ @"S", @"I", @"L", @"D", @"F", @"R" ] containsObject:one];
  if ((letter && !(*i + 1 < n && RDLIsNameCharacter([src characterAtIndex:*i + 1]))) ||
      [@[ @"%", @"&", @"@", @"!", @"#" ] containsObject:one]) {
    *i += 1;
    return one;
  }
  return nil;
}

// With no type character, Integer, or Long when too large; Decimal past Long rather than refuse it.
static id RDLIntegralLiteral(RDLNumber *number, NSString *suffix) {
  int64_t whole = [number longLongValue];
  if ([suffix isEqualToString:@"S"])
    return RDLShort((short)whole);
  if ([suffix isEqualToString:@"I"] || [suffix isEqualToString:@"%"] || [suffix isEqualToString:@"US"])
    return RDLInt((int)whole);
  if ([suffix isEqualToString:@"L"] || [suffix isEqualToString:@"&"] || [suffix isEqualToString:@"UI"])
    return RDLLong(whole);
  if ([suffix isEqualToString:@"D"] || [suffix isEqualToString:@"@"] || [suffix isEqualToString:@"UL"])
    return number;
  if ([suffix isEqualToString:@"F"] || [suffix isEqualToString:@"!"])
    return RDLSingle([number floatValue]);
  if ([suffix isEqualToString:@"R"] || [suffix isEqualToString:@"#"])
    return RDLDouble([number doubleValue]);
  if ([number compare:[RDLNumber decimalWithLong:INT32_MAX]] != NSOrderedDescending)
    return RDLInt((int32_t)whole);
  if ([number compare:[RDLNumber decimalWithLong:INT64_MAX]] != NSOrderedDescending)
    return RDLLong(whole);
  return number;
}

// As VB reads one; returns where it ends. A fraction or exponent makes a Double unless the type character says otherwise.
static NSUInteger RDLLexNumber(NSString *src, NSUInteger i, id *value) {
  NSUInteger n = src.length;
  NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
  BOOL (^digitAt)(NSUInteger) = ^BOOL(NSUInteger k) {
    return k < n && [digits characterIsMember:[src characterAtIndex:k]];
  };
  NSMutableString *plain = [NSMutableString string];
  NSUInteger at = i;
  while (digitAt(at) || (at < n && [src characterAtIndex:at] == '_' && at > i && digitAt(at - 1) && digitAt(at + 1))) {
    if ([src characterAtIndex:at] != '_')
      [plain appendFormat:@"%C", [src characterAtIndex:at]];
    at += 1;
  }
  BOOL real = NO;
  if (at < n && [src characterAtIndex:at] == '.' && digitAt(at + 1)) {
    real = YES;
    [plain appendString:@"."];
    at += 1;
    while (digitAt(at) || (at < n && [src characterAtIndex:at] == '_' && digitAt(at - 1) && digitAt(at + 1))) {
      if ([src characterAtIndex:at] != '_')
        [plain appendFormat:@"%C", [src characterAtIndex:at]];
      at += 1;
    }
  }
  if (at < n && ([src characterAtIndex:at] == 'e' || [src characterAtIndex:at] == 'E')) {
    NSUInteger sign = at + 1;
    BOOL signed_ = sign < n && ([src characterAtIndex:sign] == '+' || [src characterAtIndex:sign] == '-');
    if (digitAt(signed_ ? sign + 1 : sign)) {
      real = YES;
      [plain appendString:@"e"];
      if (signed_)
        [plain appendFormat:@"%C", [src characterAtIndex:sign]];
      at = signed_ ? sign + 1 : sign;
      while (digitAt(at))
        [plain appendFormat:@"%C", [src characterAtIndex:at++]];
    }
  }
  if ([plain hasPrefix:@"."])
    [plain insertString:@"0" atIndex:0];
  NSString *suffix = RDLLexTypeCharacter(src, &at);
  // Exactly, as a Decimal; a literal too large even for one is read as a Double.
  RDLNumber *number = [RDLNumber decimalWithText:plain];
  if (number == nil)
    *value = RDLDouble([plain doubleValue]);
  else if (!real)
    *value = RDLIntegralLiteral(number, suffix);
  else if ([suffix isEqualToString:@"D"] || [suffix isEqualToString:@"@"])
    *value = number;
  else if ([suffix isEqualToString:@"F"] || [suffix isEqualToString:@"!"])
    *value = RDLSingle((float)[plain doubleValue]);
  else
    *value = RDLDouble([plain doubleValue]);
  return at;
}

// NSNotFound when not one. As VB: a value fitting 32 bits is an Integer (&HFFFFFFFF is -1), wider is a Long.
static NSUInteger RDLLexBasedNumber(NSString *src, NSUInteger i, id *value) {
  NSUInteger n = src.length;
  if (i + 2 >= n)
    return NSNotFound;
  unichar base = [src characterAtIndex:i + 1];
  unsigned radix = (base == 'H' || base == 'h') ? 16 : (base == 'O' || base == 'o') ? 8 : (base == 'B' || base == 'b') ? 2 : 0;
  int (^digit)(unichar) = ^int(unichar c) {
    int d = c >= '0' && c <= '9' ? c - '0' : c >= 'a' && c <= 'f' ? c - 'a' + 10 : c >= 'A' && c <= 'F' ? c - 'A' + 10 : -1;
    return d >= 0 && (unsigned)d < radix ? d : -1;
  };
  if (radix == 0 || digit([src characterAtIndex:i + 2]) < 0)
    return NSNotFound;
  unsigned long long whole = 0;
  NSUInteger at = i + 2;
  while (at < n) {
    unichar c = [src characterAtIndex:at];
    if (c == '_') {
      at += 1;
      continue;
    }
    if (digit(c) < 0)
      break;
    whole = whole * radix + (unsigned long long)digit(c);
    at += 1;
  }
  NSString *suffix = RDLLexTypeCharacter(src, &at);
  if ([suffix isEqualToString:@"S"])
    *value = RDLShort((short)(unsigned short)whole);
  else if ([suffix isEqualToString:@"L"] || [suffix isEqualToString:@"&"] || [suffix isEqualToString:@"UI"] ||
           [suffix isEqualToString:@"UL"] || whole > 0xFFFFFFFFULL)
    *value = RDLLong((long long)whole);
  else
    *value = RDLInt((int)(unsigned int)whole);
  return at;
}

// M/d/yyyy or yyyy-M-d and/or a time; a 12-hour time may omit minutes and seconds. As VB: a time alone is on 1 January 0001, a date alone at midnight.
NSDate *RDLDateLiteral(NSString *text) {
  NSString *t = [text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
  if ([t length] == 0)
    return nil;
  RDLDateReading strict = RDLDateReadingBehavior10_4 | RDLDateReadingStrict;
  NSArray<NSString *> *times = @[ @"h:mm:ss a", @"h:mm a", @"h a", @"H:mm:ss" ];
  // GNUstep's NSDateFormatter matches loosely even with lenient = NO, so the pattern is chosen from the text's shape rather than by trying each.
  BOOL hasTime = [t rangeOfString:@":"].location != NSNotFound
      || [t rangeOfString:@"AM" options:NSCaseInsensitiveSearch].location != NSNotFound
      || [t rangeOfString:@"PM" options:NSCaseInsensitiveSearch].location != NSNotFound;
  NSString *datePattern = [t rangeOfString:@"/"].location != NSNotFound     ? @"M/d/yyyy"
      : [t rangeOfString:@"-"].location != NSNotFound                       ? @"yyyy-M-d"
                                                                           : nil;
  if (datePattern) {
    if (hasTime) {
      for (NSString *tm in times) {
        NSString *pattern = [NSString stringWithFormat:@"%@ %@", datePattern, tm];
        NSDate *found = RDLDateInPOSIXPattern(t, pattern, strict);
        if (found)
          return found;
      }
    } else {
      return RDLDateInPOSIXPattern(t, datePattern, strict);
    }
  }
  if (!hasTime)
    return nil;
  for (NSString *tm in times) {
    NSDate *found = RDLDateInPOSIXPattern(t, tm, strict);
    if (found == nil)
      continue;
    NSCalendar *cal = [NSCalendar currentCalendar];
    NSDateComponents *c = [cal components:NSHourCalendarUnit | NSMinuteCalendarUnit | NSSecondCalendarUnit fromDate:found];
    c.year = 1;
    c.month = 1;
    c.day = 1;
    return [cal dateFromComponents:c];
  }
  return nil;
}

// `newlines` is for the Code element: breaks become tokens, " _" continues a line, and REM begins a comment.
static NSArray *RDLLexTokens(NSString *src, NSString **outTrailing, BOOL newlines) {
  NSMutableArray *out = [NSMutableArray array];
  NSUInteger i = 0, n = src.length;
  NSUInteger lastEnd = 0;
  NSCharacterSet *digits = [NSCharacterSet decimalDigitCharacterSet];
  NSCharacterSet *letters = [NSCharacterSet letterCharacterSet];
  while (i < n) {
    NSUInteger start = i;
    unichar c = [src characterAtIndex:i];
    if (c == '\n' || c == '\r') {
      i += 1;
      if (c == '\r' && i < n && [src characterAtIndex:i] == '\n')
        i += 1;
      if (newlines)
        RDLTokAppend(out, RDLMkTok(RDLExprTokenKindNewline, @"\n", 0), src, start, i, &lastEnd);
      continue;
    }
    if (c == ' ' || c == '\t') {
      i += 1;
      continue;
    }
    if (newlines && c == '_') {
      NSUInteger j = i + 1;
      while (j < n && ([src characterAtIndex:j] == ' ' || [src characterAtIndex:j] == '\t'))
        j += 1;
      if (j < n && ([src characterAtIndex:j] == '\n' || [src characterAtIndex:j] == '\r')) {
        i = j + 1;
        if ([src characterAtIndex:j] == '\r' && i < n && [src characterAtIndex:i] == '\n')
          i += 1;
        lastEnd = i;
        continue;
      }
    }
    if (c == '\'') {
      while (i < n && [src characterAtIndex:i] != '\n')
        i += 1;
      continue;
    }
    if (newlines && (c == 'r' || c == 'R') && i + 3 <= n &&
        [[src substringWithRange:NSMakeRange(i, 3)] caseInsensitiveCompare:@"rem"] == NSOrderedSame &&
        (i + 3 == n || !RDLIsNameCharacter([src characterAtIndex:i + 3]))) {
      while (i < n && [src characterAtIndex:i] != '\n')
        i += 1;
      continue;
    }
    if (c == '"') {
      i += 1;
      NSMutableString *buf = [NSMutableString string];
      while (i < n) {
        unichar q = [src characterAtIndex:i];
        if (q == '"' && i + 1 < n && [src characterAtIndex:i + 1] == '"') {
          [buf appendString:@"\""];
          i += 2;
          continue;
        }
        if (q == '"') {
          i += 1;
          break;
        }
        if (q == '\\' && i + 1 < n) {
          [buf appendFormat:@"%C", [src characterAtIndex:i + 1]];
          i += 2;
          continue;
        }
        [buf appendFormat:@"%C", q];
        i += 1;
      }
      RDLTokAppend(out, RDLMkTok(RDLExprTokenKindString, buf, 0), src, start, i, &lastEnd);
      continue;
    }
    if ([digits characterIsMember:c] ||
        (c == '.' && i + 1 < n && [digits characterIsMember:[src characterAtIndex:i + 1]])) {
      id value = nil;
      i = RDLLexNumber(src, start, &value);
      RDLTokAppend(out, RDLMkTok(RDLExprTokenKindNumber, [src substringWithRange:NSMakeRange(start, i - start)], value),
                   src, start, i, &lastEnd);
      continue;
    }
    if (c == '&') {
      id value = nil;
      NSUInteger end = RDLLexBasedNumber(src, i, &value);
      if (end != NSNotFound) {
        i = end;
        RDLTokAppend(out, RDLMkTok(RDLExprTokenKindNumber, [src substringWithRange:NSMakeRange(start, i - start)], value),
                     src, start, i, &lastEnd);
        continue;
      }
    }
    // #1/31/2020#, #13:15:30#
    if (c == '#') {
      NSRange close = [src rangeOfString:@"#" options:0 range:NSMakeRange(i + 1, n - i - 1)];
      NSDate *date = close.location == NSNotFound
                         ? nil
                         : RDLDateLiteral([src substringWithRange:NSMakeRange(i + 1, close.location - i - 1)]);
      if (date) {
        i = NSMaxRange(close);
        RDLTokAppend(out, RDLMkTok(RDLExprTokenKindNumber, [src substringWithRange:NSMakeRange(start, i - start)], date),
                     src, start, i, &lastEnd);
        continue;
      }
    }
    if ([letters characterIsMember:c] || c == '_') {
      NSUInteger start = i;
      i += 1;
      while (i < n) {
        unichar x = [src characterAtIndex:i];
        if ([letters characterIsMember:x] || [digits characterIsMember:x] || x == '_')
          i += 1;
        else
          break;
      }
      RDLTokAppend(out, RDLMkTok(RDLExprTokenKindIdentifier, [src substringWithRange:NSMakeRange(start, i - start)], 0),
                    src, start, i, &lastEnd);
      continue;
    }
    if (i + 1 < n) {
      NSString *two = [src substringWithRange:NSMakeRange(i, 2)];
      if ([two isEqualToString:@"<>"] || [two isEqualToString:@">="] || [two isEqualToString:@"<="]) {
        i += 2;
        RDLTokAppend(out, RDLMkTok(RDLExprTokenKindOperator, two, 0), src, start, i, &lastEnd);
        continue;
      }
    }
    NSString *one = [src substringWithRange:NSMakeRange(i, 1)];
    if ([@"+-*/\\^&=<>%" rangeOfString:one].location != NSNotFound) {
      i += 1;
      RDLTokAppend(out, RDLMkTok(RDLExprTokenKindOperator, one, 0), src, start, i, &lastEnd);
      continue;
    }
    if ([@"(),.!" rangeOfString:one].location != NSNotFound) {
      i += 1;
      RDLTokAppend(out, RDLMkTok(RDLExprTokenKindPunctuation, one, 0), src, start, i, &lastEnd);
      continue;
    }
    // Kept as a token the parser refuses, so the expression reports as only partly understood rather than silently losing a character.
    i += 1;
    RDLTokAppend(out, RDLMkTok(RDLExprTokenKindInvalid, one, 0), src, start, i, &lastEnd);
  }
  if (outTrailing)
    *outTrailing = [src substringWithRange:NSMakeRange(lastEnd, n - lastEnd)];
  return out;
}

static NSArray *RDLLexKeepingTrivia(NSString *src, NSString **outTrailing) {
  return RDLLexTokens(src, outTrailing, NO);
}

static NSArray *RDLLex(NSString *src) {
  return RDLLexTokens(src, NULL, NO);
}

NSArray *RDLLexCode(NSString *src) {
  return RDLLexTokens(src, NULL, YES);
}

#pragma mark - Parser

@interface RDLExpressionParser : NSObject
@property (nonatomic, strong) NSArray *toks;
@property (nonatomic, assign) NSUInteger i;
// The tree still comes back unchanged, so existing reports render the same, but callers can tell it was not a whole expression.
@property (nonatomic, assign) BOOL missing;
- (RDLExprNode *)parse;
@end

@implementation RDLExpressionParser

- (RDLTok *)peek {
  return _i < [_toks count] ? _toks[_i] : nil;
}
- (RDLTok *)eat {
  RDLTok *t = [self peek];
  _i += 1;
  return t;
}
- (BOOL)matchOp:(NSString *)v {
  RDLTok *t = [self peek];
  if (t == nil)
    return NO;
  NSString *want = [v lowercaseString];
  if (t.kind == RDLExprTokenKindOperator && [t.s caseInsensitiveCompare:want] == NSOrderedSame) {
    _i += 1;
    return YES;
  }
  if (t.kind == RDLExprTokenKindIdentifier && [t.s caseInsensitiveCompare:want] == NSOrderedSame) {
    NSString *w = want;
    if ([w isEqualToString:@"and"] || [w isEqualToString:@"andalso"] || [w isEqualToString:@"or"] ||
        [w isEqualToString:@"orelse"] || [w isEqualToString:@"xor"] || [w isEqualToString:@"not"] ||
        [w isEqualToString:@"mod"] || [w isEqualToString:@"like"] || [w isEqualToString:@"is"] ||
        [w isEqualToString:@"isnot"]) {
      _i += 1;
      return YES;
    }
  }
  return NO;
}
- (BOOL)matchP:(NSString *)v {
  RDLTok *t = [self peek];
  if (t && t.kind == RDLExprTokenKindPunctuation && [t.s isEqualToString:v]) {
    _i += 1;
    return YES;
  }
  return NO;
}

- (RDLExprNode *)parse {
  if ([_toks count] == 0)
    return RDLLit(@"");
  return [self parseOr];
}
- (RDLExprNode *)parseOr {
  RDLExprNode *left = [self parseAnd];
  for (;;) {
    if ([self matchOp:@"orelse"])
      left = RDLOp(RDLExprOperatorOrElse, left, [self parseAnd]);
    else if ([self matchOp:@"or"])
      left = RDLOp(RDLExprOperatorOr, left, [self parseAnd]);
    else if ([self matchOp:@"xor"])
      left = RDLOp(RDLExprOperatorXor, left, [self parseAnd]);
    else
      break;
  }
  return left;
}
- (RDLExprNode *)parseAnd {
  RDLExprNode *left = [self parseNot];
  for (;;) {
    if ([self matchOp:@"andalso"])
      left = RDLOp(RDLExprOperatorAndAlso, left, [self parseNot]);
    else if ([self matchOp:@"and"])
      left = RDLOp(RDLExprOperatorAnd, left, [self parseNot]);
    else
      break;
  }
  return left;
}
- (RDLExprNode *)parseNot {
  if ([self matchOp:@"not"])
    return RDLOp(RDLExprOperatorNot, [self parseNot], nil);
  return [self parseCmp];
}
- (RDLExprNode *)parseCmp {
  RDLExprNode *left = [self parseConcat];
  RDLTok *t = [self peek];
  RDLExprOperator op = RDLExprOperatorNone;
  if (t && t.kind == RDLExprTokenKindOperator) {
    static NSDictionary *byText = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
      byText = @{
        @"=" : @(RDLExprOperatorEqual),
        @"<>" : @(RDLExprOperatorNotEqual),
        @">" : @(RDLExprOperatorGreater),
        @"<" : @(RDLExprOperatorLess),
        @">=" : @(RDLExprOperatorGreaterOrEqual),
        @"<=" : @(RDLExprOperatorLessOrEqual)
      };
    });
    NSNumber *found = byText[t.s ?: @""];
    if (found)
      op = (RDLExprOperator)[found integerValue];
  } else if (t && t.kind == RDLExprTokenKindIdentifier) {
    if ([t.s caseInsensitiveCompare:@"like"] == NSOrderedSame)
      op = RDLExprOperatorLike;
    else if ([t.s caseInsensitiveCompare:@"isnot"] == NSOrderedSame)
      op = RDLExprOperatorIsNot;
    else if ([t.s caseInsensitiveCompare:@"is"] == NSOrderedSame)
      op = RDLExprOperatorIs;
  }
  if (op != RDLExprOperatorNone) {
    [self eat];
    left = RDLOp(op, left, [self parseConcat]);
  }
  return left;
}
- (RDLExprNode *)parseConcat {
  RDLExprNode *left = [self parseAdd];
  while ([self matchOp:@"&"])
    left = RDLOp(RDLExprOperatorConcat, left, [self parseAdd]);
  return left;
}
- (RDLExprNode *)parseAdd {
  RDLExprNode *left = [self parseMul];
  for (;;) {
    if ([self matchOp:@"+"])
      left = RDLOp(RDLExprOperatorAdd, left, [self parseMul]);
    else if ([self matchOp:@"-"])
      left = RDLOp(RDLExprOperatorSubtract, left, [self parseMul]);
    else
      break;
  }
  return left;
}
- (RDLExprNode *)parseMul {
  RDLExprNode *left = [self parseUnary];
  for (;;) {
    if ([self matchOp:@"*"])
      left = RDLOp(RDLExprOperatorMultiply, left, [self parseUnary]);
    else if ([self matchOp:@"/"])
      left = RDLOp(RDLExprOperatorDivide, left, [self parseUnary]);
    else if ([self matchOp:@"\\"])
      left = RDLOp(RDLExprOperatorIntegerDivide, left, [self parseUnary]);
    else if ([self matchOp:@"mod"] || [self matchOp:@"%"])
      left = RDLOp(RDLExprOperatorModulo, left, [self parseUnary]);
    else
      break;
  }
  return left;
}
// A sign there binds only that operand, which keeps ^ left-associative (2^-3).
- (RDLExprNode *)parsePowOperand {
  if ([self matchOp:@"-"])
    return RDLOp(RDLExprOperatorNegate, [self parsePowOperand], nil);
  if ([self matchOp:@"+"])
    return [self parsePowOperand];
  return [self parsePostfix];
}
// VB.NET: ^ binds tighter than unary minus and associates left: -2^2 is -4 and 2^3^2 is 64.
- (RDLExprNode *)parsePow {
  RDLExprNode *left = [self parsePostfix];
  while ([self matchOp:@"^"])
    left = RDLOp(RDLExprOperatorPower, left, [self parsePowOperand]);
  return left;
}
- (RDLExprNode *)parseUnary {
  if ([self matchOp:@"-"])
    return RDLOp(RDLExprOperatorNegate, [self parseUnary], nil);
  if ([self matchOp:@"+"])
    return [self parseUnary];
  if ([self matchOp:@"not"])
    return RDLOp(RDLExprOperatorNot, [self parseUnary], nil);
  return [self parsePow];
}
- (RDLExprNode *)parseCall:(NSString *)name {
  [self matchP:@"("];
  RDLExprNode *a = [[RDLExprNode alloc] init];
  a.kind = RDLExprNodeKindCall;
  a.name = name;
  if ([self peek].kind != RDLExprTokenKindPunctuation || ![[self peek].s isEqualToString:@")"]) {
    [a.args addObject:[self parseOr]];
    while ([self matchP:@","])
      [a.args addObject:[self parseOr]];
  }
  if (![self matchP:@")"])
    _missing = YES;  // the arguments run out before the call is closed
  return a;
}
- (RDLExprNode *)parseIdent {
  RDLTok *idTok = [self eat];
  NSString *ident = idTok.s ?: @"";
  NSString *low = [ident lowercaseString];
  if ([low isEqualToString:@"true"])
    return RDLLit(RDLYes(YES));
  if ([low isEqualToString:@"false"])
    return RDLLit(RDLYes(NO));
  if ([low isEqualToString:@"nothing"] || [low isEqualToString:@"null"])
    return RDLLit([NSNull null]);
  if ([low isEqualToString:@"vbcrlf"] || [low isEqualToString:@"vbnewline"])
    return RDLLit(@"\r\n");
  if ([low isEqualToString:@"vblf"])
    return RDLLit(@"\n");
  if ([low isEqualToString:@"vbcr"])
    return RDLLit(@"\r");
  if ([low isEqualToString:@"vbtab"])
    return RDLLit(@"\t");
  NSDictionary<NSString *, NSNumber *> *named = @{
    @"vbgeneraldate" : @0, @"vblongdate" : @1, @"vbshortdate" : @2, @"vblongtime" : @3, @"vbshorttime" : @4,
    @"vbtrue" : @-1, @"vbfalse" : @0, @"vbusedefault" : @-2, @"vbbinarycompare" : @0, @"vbtextcompare" : @1, @"vbusesystemdayofweek" : @0, @"vbsunday" : @1, @"vbmonday" : @2,
    @"vbtuesday" : @3, @"vbwednesday" : @4, @"vbthursday" : @5, @"vbfriday" : @6, @"vbsaturday" : @7, @"vbusesystem" : @0,
    @"vbfirstjan1" : @1, @"vbfirstfourdays" : @2, @"vbfirstfullweek" : @3, @"vbuppercase" : @1, @"vblowercase" : @2,
    @"vbpropercase" : @3
  };
  if (named[low])
    return RDLLit(RDLInt([named[low] intValue]));
  RDLTok *next = [self peek];
  if (next && next.kind == RDLExprTokenKindPunctuation && [next.s isEqualToString:@"("])
    return [self parseCall:ident];
  if ([low isEqualToString:@"now"] || [low isEqualToString:@"today"] || [low isEqualToString:@"timeofday"] ||
      [low isEqualToString:@"timer"] || [low isEqualToString:@"datestring"] || [low isEqualToString:@"timestring"]) {
    RDLExprNode *c = [[RDLExprNode alloc] init];
    c.kind = RDLExprNodeKindCall;
    c.name = ident;
    return c;
  }
  if ([self matchP:@"!"]) {
    RDLTok *nameTok = [self eat];
    NSString *name = nameTok.s ?: @"";
    NSString *prop = @"Value";
    // Globals! and User! have no property: a dot reads a member of the value (Globals!ExecutionTime.Year).
    BOOL hasProperty = ![low isEqualToString:@"globals"] && ![low isEqualToString:@"user"];
    // Globals!PageNumber.Value still means the value itself.
    if (!hasProperty && _i + 1 < [_toks count] && [((RDLTok *)_toks[_i]).s isEqualToString:@"."] &&
        [((RDLTok *)_toks[_i + 1]).s caseInsensitiveCompare:@"Value"] == NSOrderedSame &&
        !(_i + 2 < [_toks count] && [((RDLTok *)_toks[_i + 2]).s isEqualToString:@"("]))
      hasProperty = YES;
    if (hasProperty && [self matchP:@"."]) {
      RDLTok *p = [self eat];
      if (p.s)
        prop = p.s;
    }
    RDLExprNode *a = [[RDLExprNode alloc] init];
    a.name = name;
    a.prop = prop;
    if ([low isEqualToString:@"fields"])
      a.kind = RDLExprNodeKindField;
    else if ([low isEqualToString:@"parameters"])
      a.kind = RDLExprNodeKindParameter;
    else if ([low isEqualToString:@"globals"])
      a.kind = RDLExprNodeKindGlobal;
    else if ([low isEqualToString:@"user"])
      a.kind = RDLExprNodeKindUser;
    else if ([low isEqualToString:@"reportitems"])
      a.kind = RDLExprNodeKindReportItem;
    else if ([low isEqualToString:@"variables"])
      a.kind = RDLExprNodeKindVariable;
    else
      a.kind = RDLExprNodeKindIdentifier;
    return a;
  }
  // Code.Fn(...) or a custom assembly's Instance.Method(...): not executable, but parsed so the rest of the expression is kept.
  if ([self matchP:@"."]) {
    RDLTok *memberTok = [self eat];
    NSString *member = memberTok.s ?: @"";
    RDLExprNode *a = [[RDLExprNode alloc] init];
    a.kind = RDLExprNodeKindMember;
    a.name = [NSString stringWithFormat:@"%@.%@", ident, member];
    // A dotted namespace and class are one name up to its arguments; only a shared constant ends it sooner (Math.PI.ToString()).
    NSSet<NSString *> *constants = [NSSet setWithArray:@[
      @"math.pi", @"math.e", @"string.empty", @"midpointrounding.toeven", @"midpointrounding.awayfromzero",
      @"dateformat.generaldate", @"dateformat.longdate", @"dateformat.shortdate", @"dateformat.longtime",
      @"dateformat.shorttime", @"tristate.true", @"tristate.false", @"tristate.usedefault", @"comparemethod.binary",
      @"comparemethod.text", @"firstdayofweek.system", @"firstdayofweek.sunday", @"firstdayofweek.monday",
      @"firstdayofweek.tuesday", @"firstdayofweek.wednesday", @"firstdayofweek.thursday", @"firstdayofweek.friday",
      @"firstdayofweek.saturday", @"firstweekofyear.system", @"firstweekofyear.jan1", @"firstweekofyear.firstfourdays",
      @"firstweekofyear.firstfullweek", @"dateinterval.year", @"dateinterval.quarter", @"dateinterval.month",
      @"dateinterval.dayofyear", @"dateinterval.day", @"dateinterval.weekofyear", @"dateinterval.weekday",
      @"dateinterval.hour", @"dateinterval.minute", @"dateinterval.second", @"vbstrconv.uppercase",
      @"vbstrconv.lowercase", @"vbstrconv.propercase"
    ]];
    while (![constants containsObject:[a.name lowercaseString]] && [self peek].kind == RDLExprTokenKindPunctuation &&
           [[self peek].s isEqualToString:@"."]) {
      [self matchP:@"."];
      a.name = [a.name stringByAppendingFormat:@".%@", [self eat].s ?: @""];
    }
    if ([self matchP:@"("]) {
      if (![self matchP:@")"]) {
        do {
          [a.args addObject:[self parseOr]];
        } while ([self matchP:@","]);
        [self matchP:@")"];
      }
    }
    return a;
  }
  RDLExprNode *a = [[RDLExprNode alloc] init];
  a.kind = RDLExprNodeKindIdentifier;
  a.name = ident;
  return a;
}
- (RDLExprNode *)parsePostfix {
  RDLExprNode *target = [self parsePrimary];
  while ([self matchP:@"."]) {
    RDLTok *memberTok = [self peek];
    if (memberTok.kind != RDLExprTokenKindIdentifier)
      break;
    [self eat];
    RDLExprNode *member = [[RDLExprNode alloc] init];
    member.kind = RDLExprNodeKindMethod;
    member.name = memberTok.s ?: @"";
    [member.args addObject:target];
    if ([self matchP:@"("] && ![self matchP:@")"]) {
      do {
        [member.args addObject:[self parseOr]];
      } while ([self matchP:@","]);
      [self matchP:@")"];
    }
    target = member;
  }
  return target;
}

- (RDLExprNode *)parsePrimary {
  RDLTok *t = [self peek];
  // The expression ended where a value should be ("=1 +").
  if (t == nil) {
    _missing = YES;
    return RDLLit([NSNull null]);
  }
  if (t.kind == RDLExprTokenKindNumber) {
    [self eat];
    return RDLLit(t.value);
  }
  if (t.kind == RDLExprTokenKindString) {
    [self eat];
    return RDLLit(t.s);
  }
  if (t.kind == RDLExprTokenKindPunctuation && [t.s isEqualToString:@"("]) {
    [self eat];
    RDLExprNode *v = [self parseOr];
    if (![self matchP:@")"])
      _missing = YES;  // an opening bracket with nothing to close it
    return v;
  }
  if (t.kind == RDLExprTokenKindIdentifier)
    return [self parseIdent];
  // Skipped, as it always was, and now reported.
  [self eat];
  _missing = YES;
  return RDLLit([NSNull null]);
}
@end

static RDLExprNode *RDLParseReportingRest(NSString *src, BOOL *outComplete);

RDLExprNode *RDLParse(NSString *src) {
  return RDLParseReportingRest(src, NULL);
}

// The tree is left as it was so existing reports render the same; RDLChecker reports what was left over.
static RDLExprNode *RDLParseReportingRest(NSString *src, BOOL *outComplete) {
  if (outComplete)
    *outComplete = YES;
  if (src == nil || ![src hasPrefix:@"="])
    return nil;
  RDLExpressionParser *p = [[RDLExpressionParser alloc] init];
  p.toks = RDLLex([src substringFromIndex:1]);
  p.i = 0;
  RDLExprNode *root = [p parse];
  // Whole means nothing left over at the end and nothing missing in the middle.
  if (outComplete)
    *outComplete = p.i >= [p.toks count] && !p.missing;
  return root;
}

NSString *RDLPrint(RDLExprNode *a) {
  if (a == nil)
    return @"";
  if (a.kind == RDLExprNodeKindLiteral) {
    if (RDLIsNothing(a.value))
      return @"Nothing";
    BOOL pv = NO;
    if (RDLAsBoolObj(a.value, &pv))
      return pv ? @"True" : @"False";
    if ([a.value isKindOfClass:[NSString class]])
      return [NSString stringWithFormat:@"\"%@\"", a.value];
    return RDLStr(a.value);
  }
  if (a.kind == RDLExprNodeKindField)
    return [NSString stringWithFormat:@"Fields!%@.%@", a.name, a.prop];
  if (a.kind == RDLExprNodeKindParameter)
    return [NSString stringWithFormat:@"Parameters!%@.%@", a.name, a.prop];
  if (a.kind == RDLExprNodeKindGlobal)
    return [NSString stringWithFormat:@"Globals!%@", a.name];
  if (a.kind == RDLExprNodeKindUser)
    return [NSString stringWithFormat:@"User!%@", a.name];
  if (a.kind == RDLExprNodeKindVariable)
    return [NSString stringWithFormat:@"Variables!%@.%@", a.name, a.prop];
  if (a.kind == RDLExprNodeKindIdentifier)
    return a.name ?: @"";
  if (a.kind == RDLExprNodeKindCall) {
    NSMutableArray *parts = [NSMutableArray array];
    for (RDLExprNode *c in a.args)
      [parts addObject:RDLPrint(c)];
    return [NSString stringWithFormat:@"%@(%@)", a.name, [parts componentsJoinedByString:@","]];
  }
  NSString *op = RDLStringFromExprOperator(a.op);
  if ([a.args count] == 1)
    return [NSString stringWithFormat:@"(%@ %@)", op, RDLPrint(a.args[0])];
  if ([a.args count] >= 2)
    return [NSString stringWithFormat:@"(%@ %@ %@)", RDLPrint(a.args[0]), op, RDLPrint(a.args[1])];
  return op;
}

#pragma mark - RDLValue

@implementation RDLValue

+ (instancetype)valueWithSource:(NSString *)source {
  if ([source length] == 0)
    return nil;
  RDLExpr *expr = [RDLExpr expressionWithSource:source];
  return expr ? [self expression:expr] : [self literal:source];
}

+ (instancetype)literal:(NSString *)text {
  RDLValue *v = [[RDLValue alloc] init];
  v->_literal = [text copy];
  return v;
}

+ (instancetype)expression:(RDLExpr *)expression {
  RDLValue *v = [[RDLValue alloc] init];
  v->_expression = expression;
  return v;
}

- (BOOL)isExpression {
  return _expression != nil;
}

- (NSString *)source {
  return _expression ? [_expression source] : _literal;
}

- (id)evaluateInScope:(RDLEvalScope *)scope {
  return _expression ? [_expression evaluateInScope:scope] : (_literal ?: @"");
}

- (NSString *)evaluateTextInScope:(RDLEvalScope *)scope {
  return RDLStr([self evaluateInScope:scope]);
}

- (BOOL)evaluateBoolInScope:(RDLEvalScope *)scope {
  id v = [self evaluateInScope:scope];
  if ([v isKindOfClass:[RDLNumber class]])
    return ![(RDLNumber *)v isZero];
  if ([v isKindOfClass:[NSNumber class]])
    return [v boolValue];
  NSString *s = RDLStr(v);
  return [s caseInsensitiveCompare:@"true"] == NSOrderedSame || [s isEqualToString:@"1"];
}

- (NSString *)description {
  return [NSString stringWithFormat:@"<RDLValue %@>", [self source]];
}

// Same kind (literal or expression) and same text.
- (BOOL)isEqual:(id)other {
  if (other == self)
    return YES;
  if (![other isKindOfClass:[RDLValue class]])
    return NO;
  RDLValue *value = other;
  return value.isExpression == self.isExpression && [value.source isEqualToString:self.source];
}

- (NSUInteger)hash {
  return [[self source] hash];
}

@end

#pragma mark - RDLExpr

// Left over first: the text it points at says more than "something is missing".
static RDLExprCompleteness RDLCompletenessOf(RDLExpressionParser *p) {
  if (p.i < [p.toks count])
    return RDLExprCompletenessLeftovers;
  return p.missing ? RDLExprCompletenessMissing : RDLExprCompletenessWhole;
}

@implementation RDLExpr {
  NSString *_prefix;    // up to and including the leading "="
  NSArray *_toks;       // each carries its lexeme and the trivia before it
  NSString *_trailing;  // whitespace after the last token
  RDLExprNode *_ast;
  RDLExprCompleteness _completeness;
}

+ (BOOL)isExpressionSource:(NSString *)source {
  return [source hasPrefix:@"="];
}

+ (instancetype)expressionWithSource:(NSString *)source {
  if (![self isExpressionSource:source])
    return nil;
  RDLExpr *e = [[RDLExpr alloc] init];
  e->_prefix = [source substringToIndex:1];
  NSString *body = [source substringFromIndex:1];
  NSString *trailing = @"";
  e->_toks = RDLLexKeepingTrivia(body, &trailing);
  e->_trailing = trailing;
  RDLExpressionParser *p = [[RDLExpressionParser alloc] init];
  p.toks = e->_toks;
  p.i = 0;
  e->_ast = [p parse];
  e->_completeness = RDLCompletenessOf(p);
  return e;
}

// Found as a three-token run, not by matching text, so nothing inside a string is renamed.
- (NSString *)sourceRenamingReferenceIn:(NSString *)collection from:(NSString *)name to:(NSString *)newName {
  if ([collection length] == 0 || [name length] == 0 || [newName length] == 0)
    return nil;
  BOOL renamed = NO;
  NSMutableString *out = [NSMutableString stringWithString:_prefix ?: @""];
  for (NSUInteger i = 0; i < [_toks count]; i++) {
    RDLTok *t = _toks[i];
    NSString *text = t.text ?: @"";
    if (i >= 2) {
      RDLTok *head = _toks[i - 2], *bang = _toks[i - 1];
      if (head.kind == RDLExprTokenKindIdentifier &&
          [head.s caseInsensitiveCompare:collection] == NSOrderedSame &&
          bang.kind == RDLExprTokenKindPunctuation && [bang.s isEqualToString:@"!"] &&
          [t.s isEqualToString:name]) {
        text = newName;
        renamed = YES;
      }
    }
    [out appendString:t.leading ?: @""];
    [out appendString:text];
  }
  [out appendString:_trailing ?: @""];
  return renamed ? out : nil;
}

- (NSString *)source {
  NSMutableString *out = [NSMutableString stringWithString:_prefix ?: @""];
  for (RDLTok *t in _toks) {
    [out appendString:t.leading ?: @""];
    [out appendString:t.text ?: @""];
  }
  [out appendString:_trailing ?: @""];
  return out;
}


- (RDLExprNode *)root {
  return _ast;
}

- (BOOL)parsedCompletely {
  return _completeness == RDLExprCompletenessWhole;
}

- (RDLExprCompleteness)completeness {
  return _completeness;
}

+ (NSArray<RDLExprToken *> *)tokensForSource:(NSString *)source {
  NSMutableArray *out = [NSMutableArray array];
  if ([source length] == 0)
    return out;

  void (^add)(NSRange, RDLExprTokenKind, NSUInteger) = ^(NSRange r, RDLExprTokenKind kind, NSUInteger line) {
    if (r.length == 0)
      return;
    RDLExprToken *tok = [[RDLExprToken alloc] init];
    tok.range = r;
    tok.kind = kind;
    tok.text = [source substringWithRange:r];
    tok.line = line ?: 1;
    [out addObject:tok];
  };

  // The leading "=" is punctuation the lexer never sees.
  if (![self isExpressionSource:source]) {
    add(NSMakeRange(0, [source length]), RDLExprTokenKindTrivia, 1);
    return out;
  }
  add(NSMakeRange(0, 1), RDLExprTokenKindPunctuation, 1);

  NSString *body = [source substringFromIndex:1];
  NSString *trailing = nil;
  NSArray *toks = RDLLexKeepingTrivia(body, &trailing);
  NSUInteger at = 1;  // past the "="
  for (NSUInteger i = 0; i < [toks count]; i++) {
    RDLTok *t = toks[i];
    RDLTok *next = i + 1 < [toks count] ? toks[i + 1] : nil;
    add(NSMakeRange(at, [t.leading length]), RDLExprTokenKindTrivia, t.line);
    at += [t.leading length];
    add(NSMakeRange(at, [t.text length]), RDLKindOfToken(t, next), t.line);
    at += [t.text length];
  }
  add(NSMakeRange(at, [trailing length]), RDLExprTokenKindTrivia, 1);
  return out;
}

// Built from part of a token stream the Code element lexed, without re-lexing.
+ (instancetype)expressionWithTokens:(NSArray *)tokens range:(NSRange)range {
  RDLExpr *e = [[RDLExpr alloc] init];
  e->_prefix = @"=";
  e->_trailing = @"";
  e->_toks = [tokens subarrayWithRange:range];
  RDLExpressionParser *p = [[RDLExpressionParser alloc] init];
  p.toks = e->_toks;
  p.i = 0;
  e->_ast = [p parse];
  e->_completeness = RDLCompletenessOf(p);
  return e;
}

+ (NSArray<RDLExprToken *> *)codeTokensForSource:(NSString *)source {
  NSMutableArray *out = [NSMutableArray array];
  if ([source length] == 0)
    return out;
  NSString *trailing = nil;
  NSArray *toks = RDLLexTokens(source, &trailing, YES);
  NSUInteger at = 0;
  for (NSUInteger i = 0; i < [toks count]; i++) {
    RDLTok *t = toks[i];
    RDLTok *next = i + 1 < [toks count] ? toks[i + 1] : nil;
    if ([t.leading length]) {
      RDLExprToken *trivia = [[RDLExprToken alloc] init];
      trivia.range = NSMakeRange(at, [t.leading length]);
      trivia.kind = RDLExprTokenKindTrivia;
      trivia.text = t.leading;
      trivia.line = t.line;
      [out addObject:trivia];
      at += [t.leading length];
    }
    RDLExprToken *tok = [[RDLExprToken alloc] init];
    tok.range = NSMakeRange(at, [t.text length]);
    tok.kind = t.kind == RDLExprTokenKindNewline ? t.kind : RDLKindOfToken(t, next);
    tok.text = t.text;
    tok.line = t.line;
    [out addObject:tok];
    at += [t.text length];
  }
  return out;
}

- (id)evaluateInScope:(RDLEvalScope *)scope {
  if (_ast == nil)
    return [self source];
  // Nothing comes back as nil.
  return RDLExec(_ast, scope);
}

- (NSString *)evaluateTextInScope:(RDLEvalScope *)scope {
  return RDLStr([self evaluateInScope:scope]);
}

- (NSString *)description {
  return [NSString stringWithFormat:@"<RDLExpr %@>", [self source]];
}

@end

