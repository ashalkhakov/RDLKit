/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLExpressionTheme.h"

// Recolours RDL expressions as typed; the storage hears every change, including pastes and undo no delegate sees.
@interface RDLExpressionTextStorage : NSTextStorage

// Before token colours. Defaults to a fixed-pitch font and the control text colour.
@property (nonatomic, copy) NSDictionary<NSString *, id> *baseAttributes;
@property (nonatomic, strong) RDLExpressionTheme *theme;

// nil if the view won't give up its storage. Existing text is carried across.
+ (instancetype)installedInTextView:(NSTextView *)view;

@end
