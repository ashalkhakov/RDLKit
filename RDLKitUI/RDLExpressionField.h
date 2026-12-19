/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLExpressionTheme.h"

// A literal, or an expression after "=", coloured by which and flagged while unparseable. Set as the class in the XIB.
@interface RDLExpressionField : NSTextField
// Shown by the editor; the field only checks parsing.
@property (nonatomic, assign) RDLExpressionContext expressionContext;
@property (nonatomic, readonly) BOOL holdsExpression;
// nil unless it holds an expression that parsed completely.
@property (nonatomic, readonly, strong) RDLExpr *expression;
@end
