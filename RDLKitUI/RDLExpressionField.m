/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLExpressionField.h"

@implementation RDLExpressionField

- (BOOL)holdsExpression {
  return [RDLExpr isExpressionSource:[self stringValue]];
}

- (RDLExpr *)expression {
  if (![self holdsExpression])
    return nil;
  RDLExpr *expr = [RDLExpr expressionWithSource:[self stringValue]];
  return expr.parsedCompletely ? expr : nil;
}

// Flags only text the parser couldn't consume (dropped at run time); deeper problems are RDLChecker's.
- (void)updateExpressionAppearance {
  if (![self holdsExpression]) {
    [self setTextColor:[NSColor controlTextColor]];
    [self setToolTip:nil];
    return;
  }
  RDLExpr *expr = [RDLExpr expressionWithSource:[self stringValue]];
  BOOL whole = expr != nil && expr.parsedCompletely;
  [self setTextColor:[[RDLExpressionTheme defaultTheme] inkForSource:[self stringValue]]];
  [self setToolTip:whole ? [NSString stringWithFormat:@"An expression producing %@",
                                                      RDLExpressionContextDescription(
                                                          _expressionContext)]
                         : @"The expression ends before the text does; the rest is ignored"];
}

- (void)textDidChange:(NSNotification *)note {
  [super textDidChange:note];
  [self updateExpressionAppearance];
}

- (void)setStringValue:(NSString *)value {
  [super setStringValue:value ?: @""];
  [self updateExpressionAppearance];
}

- (void)setExpressionContext:(RDLExpressionContext)context {
  _expressionContext = context;
  [self updateExpressionAppearance];
}

@end
