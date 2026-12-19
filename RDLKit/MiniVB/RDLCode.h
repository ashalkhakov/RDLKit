/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
@class RDLEvalScope;

// A report's Code block, read and run: the small part of Visual Basic report helper functions are written in.
// Anything else (Try, With, classes, ByRef, arrays with bounds) is one of `problems`, and its statement is skipped.
@interface RDLCodeModule : NSObject
+ (instancetype)moduleWithSource:(NSString *)source;
// One each: "line 3: ...".
@property (nonatomic, readonly, copy) NSArray<NSString *> *problems;
- (BOOL)hasFunctionNamed:(NSString *)name;
// As the module spells them, sorted; Subs are not among them.
@property (nonatomic, readonly, copy) NSArray<NSString *> *functionNames;
// NO when the module has no function of that name.
- (BOOL)function:(NSString *)name takesAtLeast:(NSUInteger *)minimum atMost:(NSUInteger *)maximum;
// nil for a Sub, an unknown function, or when calls nest too deep.
- (id)callFunctionNamed:(NSString *)name arguments:(NSArray *)arguments scope:(RDLEvalScope *)scope;
- (BOOL)readVariableNamed:(NSString *)name value:(id *)value scope:(RDLEvalScope *)scope;
// Called once per render, as SSRS makes a new instance of the code for each.
- (void)reset;
@end
