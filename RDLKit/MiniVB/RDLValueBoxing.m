/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLValueBoxing.h"

// As in VB, the empty string is not Nothing: IsNothing("") is False.
BOOL RDLIsNothing(id v) {
  return v == nil || v == [NSNull null];
}

id RDLOutOfCollection(id v) {
  return v == [NSNull null] ? nil : v;
}

double RDLNum(id v) {
  if ([v isKindOfClass:[RDLNumber class]])
    return [(RDLNumber *)v doubleValue];
  if ([v isKindOfClass:[NSNumber class]])
    return [v doubleValue];
  if ([v isKindOfClass:[NSDate class]])
    return [(NSDate *)v timeIntervalSince1970] * 1000.0;
  if ([v isKindOfClass:[NSString class]]) {
    NSString *s = [(NSString *)v stringByReplacingOccurrencesOfString:@"," withString:@""];
    s = [s stringByReplacingOccurrencesOfString:@"$" withString:@""];
    return [s doubleValue];
  }
  return 0;
}

BOOL RDLNumericLikeValue(id v) {
  return [v isKindOfClass:[RDLNumber class]] || [v isKindOfClass:[NSNumber class]];
}

BOOL RDLNumericLike(id v) {
  if (RDLNumericLikeValue(v))
    return YES;
  return [v isKindOfClass:[NSString class]] && [RDLNumber doubleWithText:v] != nil;
}

id RDLYes(BOOL b) {
  return b ? @YES : @NO;
}

RDLNumber *RDLShort(int16_t v) {
  return [RDLNumber numberWithShort:v];
}

RDLNumber *RDLInt(int32_t v) {
  return [RDLNumber numberWithInteger:v];
}

RDLNumber *RDLLong(int64_t v) {
  return [RDLNumber numberWithLong:v];
}

RDLNumber *RDLDouble(double v) {
  return [RDLNumber numberWithDouble:v];
}
