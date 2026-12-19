/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLExpressionTextStorage.h"

@implementation RDLExpressionTextStorage {
  // NSTextStorage is semi-abstract: a subclass supplies the storage and the four primitives.
  NSMutableAttributedString *_backing;
  BOOL _colouring;
}

+ (instancetype)installedInTextView:(NSTextView *)view {
  NSLayoutManager *lm = [view layoutManager];
  if (lm == nil)
    return nil;
  RDLExpressionTextStorage *storage = [[self alloc] init];
  // Drawn on white: in a dark GNUstep theme the view is black and the paper-tuned colours vanish.
  [view setDrawsBackground:YES];
  [view setBackgroundColor:[NSColor whiteColor]];
  [view setInsertionPointColor:[NSColor blackColor]];
  [storage replaceCharactersInRange:NSMakeRange(0, 0) withString:[[view textStorage] string] ?: @""];
  // Moves every layout manager over; doing it by hand risks leaving one on the old storage.
  [lm replaceTextStorage:storage];
  return [view textStorage] == storage ? storage : nil;
}

- (instancetype)init {
  // Not -initWithAttributedString:, so _backing is the only place the text lives.
  if ((self = [super init])) {
    _backing = [[NSMutableAttributedString alloc] init];
    _theme = [RDLExpressionTheme defaultTheme];
    _baseAttributes = @{
      NSFontAttributeName : [NSFont userFixedPitchFontOfSize:12] ?: [NSFont systemFontOfSize:12],
      // controlTextColor is white in a dark appearance, and this is drawn on white.
      NSForegroundColorAttributeName : [NSColor blackColor],
    };
  }
  return self;
}

#pragma mark - NSTextStorage primitives

- (NSString *)string {
  return [_backing string];
}

- (NSDictionary<NSString *, id> *)attributesAtIndex:(NSUInteger)location
                                     effectiveRange:(NSRangePointer)range {
  return [_backing attributesAtIndex:location effectiveRange:range];
}

- (void)replaceCharactersInRange:(NSRange)range withString:(NSString *)str {
  [_backing replaceCharactersInRange:range withString:str];
  [self edited:NSTextStorageEditedCharacters
             range:range
    changeInLength:(NSInteger)[str length] - (NSInteger)range.length];
}

- (void)setAttributes:(NSDictionary<NSString *, id> *)attrs range:(NSRange)range {
  [_backing setAttributes:attrs range:range];
  [self edited:NSTextStorageEditedAttributes range:range changeInLength:0];
}

#pragma mark - Colouring

// Recolours the whole text: a typed quote or bracket changes everything after it.
// The mask is read before super clears it; the flag stops the attribute edit's second pass recolouring.
- (void)processEditing {
  NSUInteger mask = [self editedMask];
  [super processEditing];
  if (_colouring || (mask & NSTextStorageEditedCharacters) == 0)
    return;
  _colouring = YES;
  if ([_backing length])
    [self setAttributes:_baseAttributes range:NSMakeRange(0, [_backing length])];
  [_theme colour:self];
  _colouring = NO;
}

@end
