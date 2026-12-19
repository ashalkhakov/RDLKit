/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

// Modal editor for the report's Visual Basic code, called from expressions as Code.Name.
@interface RDLCodeEditor : NSObject

// nil if cancelled.
+ (NSString *)runForCode:(NSString *)code title:(NSString *)title;

// Built but not shown, for checks.
+ (instancetype)editorForCode:(NSString *)code title:(NSString *)title;

@property (nonatomic, copy) NSString *code;
@property (nonatomic, readonly, copy) NSArray<NSString *> *problems;
@property (nonatomic, readonly, copy) NSString *status;
@end
