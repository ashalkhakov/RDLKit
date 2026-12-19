/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"

// Exported where RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// Modal editor for report or group variables, in evaluation order; returns new objects so an edit is one undo step.
@interface RDLVariablesEditor : NSObject

// nil if cancelled. `writable` offers the Writable column (report variables only).
+ (NSArray<RDLVariable *> *)runForVariables:(NSArray<RDLVariable *> *)variables
                                      title:(NSString *)title
                                   writable:(BOOL)writable
                                     report:(RDLReport *)report;

// Built but not shown, for checks.
+ (instancetype)editorForVariables:(NSArray<RDLVariable *> *)variables
                             title:(NSString *)title
                          writable:(BOOL)writable
                            report:(RDLReport *)report;

@property (nonatomic, readonly, copy) NSArray<RDLVariable *> *variables;

- (void)addVariable:(id)sender;
- (void)removeVariable:(id)sender;
- (void)moveVariableUp:(id)sender;
- (void)moveVariableDown:(id)sender;
- (void)selectRow:(NSInteger)row;
- (void)setName:(NSString *)name value:(NSString *)value writable:(BOOL)writable atRow:(NSUInteger)row;

// NO for a missing, invalid or duplicate name, which the panel then reports.
- (BOOL)validate;
@end

// Values compared as written.
RDLKITUI_EXPORT BOOL RDLVariablesEqual(NSArray<RDLVariable *> *a, NSArray<RDLVariable *> *b);
