/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

// How each expression token kind looks; mid-tone colours that read on both light and dark fields.
@interface RDLExpressionTheme : NSObject

+ (instancetype)defaultTheme;

// nil for kinds that take the surrounding text's attributes (trivia, plain identifiers).
- (NSDictionary<NSString *, id> *)attributesForKind:(RDLExprTokenKind)kind;

// For text drawn once; edited text uses RDLExpressionTextStorage.
- (void)colour:(NSMutableAttributedString *)text;

// Distinguishes a literal, an expression, and one that didn't parse to the end.
- (NSColor *)inkForSource:(NSString *)source;

@end
