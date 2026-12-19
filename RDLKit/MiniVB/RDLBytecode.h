/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// The language's stack machine and bytecode. Instructions are 32-bit words: an opcode, then its operands inline; larger operands are constant indexes.
#import <Foundation/Foundation.h>
#import "RDLExpressionInternal.h"
#import "RDLCodeInternal.h"
#import "RDLCode.h"

// Exported where built for Windows, imported elsewhere.
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

typedef NS_ENUM(int32_t, RDLOpcode) {
  RDLOpcodeUnspecified = 0,
  // --- values
  RDLOpcodePushConstant,   // k: push constants[k]
  RDLOpcodePushNothing,    // push Nothing
  RDLOpcodePop,            // drop the top
  // k: the node, whose name and property say which.
  RDLOpcodeLoadField,
  RDLOpcodeLoadParameter,
  RDLOpcodeLoadGlobal,
  RDLOpcodeLoadUser,
  RDLOpcodeLoadReportItem,
  RDLOpcodeLoadVariable,
  // --- operators
  RDLOpcodeOperate,          // op: the two operands on top, as VB does op
  RDLOpcodeBooleanOperand,   // the top as And's operand reads it
  RDLOpcodeToBoolean,        // the top as a condition reads it: CBool, or its error
  // AndAlso and OrElse. orElse, target: an error or a left side equal to orElse becomes the answer and jumps; otherwise it is dropped.
  RDLOpcodeJumpIfSettled,
  // --- control
  RDLOpcodeJump,             // target
  RDLOpcodeJumpIfBoolean,    // value, target: take the top; go to target when it is value
  // drop, target: on an error at the top, drop it and `drop` values beneath, push it back and jump.
  RDLOpcodeBailIfError,
  RDLOpcodeReturn,           // the top is the expression's value
  // --- calls. argc is how many values are on top, first argument deepest.
  RDLOpcodeCallCode,         // k, argc: the report's function named by reference k
  // f, k, argc: function f, named constants[k]. Nothing is called when an argument failed; the first failure is the value.
  RDLOpcodeCallFunction,
  RDLOpcodeCallLibrary,      // k, argc: any other name, as the library resolves it
  RDLOpcodeCallForm,         // form, k, argc: a form of the language, by name k
  RDLOpcodeCallLazyForm,     // form, k: its node, whose arguments it evaluates itself
  // k, argc, h: inside the report's code, h (or -1) names the head before the first dot, which may be a variable whose members are meant.
  RDLOpcodeCallMember,
  RDLOpcodeCallMethod,       // k, argc: a member of the value beneath the arguments
  // --- the report's code. k is a name reference; slot a frame slot; r a loop's
  // registers.
  RDLOpcodeLoadName,             // k: a local, else a module variable, a function, the name
  RDLOpcodeStoreName,            // k: take the top and assign it; push what was stored
  RDLOpcodeDeclareLocal,         // slot, type: take the top, declare it; push what was stored
  RDLOpcodeDeclareLocalUnlessSet, // slot, type: take the top; declare it if the slot is unset
  RDLOpcodeStoreLocal,           // slot: take the top and keep it as it is
  RDLOpcodeReturnIfError,        // when the top is an error, the function returns it
  RDLOpcodeReturnIfAnyError,     // n: the same for the top n, deepest first
  RDLOpcodeSetReturn,            // hasValue: what Return gives back (taken from the top)
  RDLOpcodeExitFunction,
  RDLOpcodeForPrepare,           // r: take start, limit and step (Nothing for 1)
  RDLOpcodePushLoopNumber,       // r: the counter, as a number
  RDLOpcodeForTest,              // r, target: go to target when the loop is done
  RDLOpcodeForStep,              // r, k: the counter from variable k, plus the step
  RDLOpcodeForEachPrepare,       // r: take the collection
  RDLOpcodeForEachNext,          // r, target: push the next item, or go to target
  RDLOpcodeLoopStart,            // r
  RDLOpcodeLoopRound,            // r, target: go to target when the loop has run too long
};

// Calls that need the scope or choose among their arguments.
typedef NS_ENUM(int32_t, RDLForm) {
  RDLFormUnspecified = 0,
  RDLFormIIf,
  RDLFormSwitch,
  RDLFormChoose,
  RDLFormNow,
  RDLFormToday,
  RDLFormClock,        // TimeOfDay, Timer, DateString, TimeString
  RDLFormJoin,
  RDLFormUnion,
  RDLFormInScope,
  RDLFormLevel,
  // Lazy: these evaluate their arguments themselves, over other rows.
  RDLFormAggregate,    // Sum, Count, ..., RowNumber
  RDLFormRunningValue,
  RDLFormLookup,       // Lookup, LookupSet, MultiLookup
  RDLFormPrevious,
};

// Beyond these a render gives up rather than hang.
static const NSUInteger kRDLCodeLoopLimit = 1000000;
static const NSUInteger kRDLCodeCallDepthLimit = 64;

typedef id (*RDLFunctionHandler)(NSString *name, NSArray *vals, RDLEvalScope *scope);

@interface RDLChunk : NSObject
@property (nonatomic, readonly) const int32_t *words;
@property (nonatomic, readonly) NSUInteger wordCount;
@property (nonatomic, readonly) __unsafe_unretained id *constants;  // owned by the chunk
@property (nonatomic, readonly) const RDLFunctionHandler *handlers;
@property (nonatomic, readonly) NSUInteger maxStack;
// For tests and for reading.
- (NSString *)disassembly;
@end

// Resolved when the module was read; the lookup order is the language's.
@interface RDLNameReference : NSObject {
 @public
  NSInteger _slot;         // -1: not a local of the function
  NSInteger _moduleIndex;  // -1: not a variable of the module
  BOOL _isFunction;
}
@property (nonatomic, copy) NSString *name;  // as written
@property (nonatomic, copy) NSString *key;   // lower-cased
@property (nonatomic, weak) RDLCodeModule *module;
@end

@interface RDLCodeContext : NSObject
@property (nonatomic, weak) RDLCodeModule *module;
@property (nonatomic, copy) NSDictionary<NSString *, NSNumber *> *moduleSlots;
@property (nonatomic, copy) NSSet<NSString *> *moduleFunctions;
// nil at the top of the module, where nothing is local.
@property (nonatomic, copy) NSDictionary<NSString *, NSNumber *> *localSlots;
@property (nonatomic, assign) NSUInteger registerCount;
@end

// Not Nothing: an unset local lets its name mean the module's variable or function instead.
RDLKIT_EXPORT id RDLUnsetSlot(void);

@interface RDLCodeFrame : NSObject {
 @public
  __strong id *_slots;
  RDLCodeType *_types;
  NSUInteger _slotCount;
  double *_numbers;         // three to a loop: counter, limit, step
  NSUInteger *_counts;      // how many times a loop has gone round
  __strong id *_lists;      // what a For Each goes through
  NSUInteger _registerCount;
}
@property (nonatomic, strong) id returnValue;
@property (nonatomic, assign) BOOL returned;
- (instancetype)initWithSlots:(NSUInteger)slots registers:(NSUInteger)registers;
@end

// --- the compiler
RDLKIT_EXPORT RDLChunk *RDLCompileExpression(RDLExprNode *node);
RDLKIT_EXPORT RDLChunk *RDLChunkForNode(RDLExprNode *node);
RDLKIT_EXPORT RDLChunk *RDLCompileCodeExpression(RDLExprNode *node, RDLCodeContext *context);
// The context's locals are the function's slots; its register count is filled in.
RDLKIT_EXPORT RDLChunk *RDLCompileCodeBody(NSArray<RDLCodeStatement *> *body, RDLCodeContext *context);
// By lower-cased name: parameters, then its own name for a Function, then what its statements declare or assign.
RDLKIT_EXPORT NSDictionary<NSString *, NSNumber *> *RDLCodeLocalSlots(RDLCodeFunction *function);

// --- the machine
RDLKIT_EXPORT id RDLRunChunk(RDLChunk *chunk, RDLEvalScope *scope);

// --- what the machine calls in the runtime library
RDLKIT_EXPORT RDLFunctionHandler RDLFunctionHandlerNamed(NSString *lowercaseName);
RDLKIT_EXPORT RDLForm RDLFormNamed(NSString *lowercaseName);
RDLKIT_EXPORT id RDLLoadReference(RDLOpcode opcode, RDLExprNode *node, RDLEvalScope *scope);
RDLKIT_EXPORT id RDLCallLibrary(NSString *name, NSArray *vals, RDLEvalScope *scope);
RDLKIT_EXPORT id RDLCallForm(RDLForm form, NSString *lowercaseName, NSArray *vals, RDLEvalScope *scope);
RDLKIT_EXPORT id RDLCallLazyForm(RDLForm form, NSString *lowercaseName, NSArray<RDLExprNode *> *args,
                                     RDLEvalScope *scope);
// `head`, when given and found, makes it a member of that value instead.
RDLKIT_EXPORT id RDLCallMember(NSString *dottedName, NSArray *vals, id head, BOOL headFound,
                                   RDLEvalScope *scope);
RDLKIT_EXPORT id RDLCallMethod(NSString *name, NSArray *vals, RDLEvalScope *scope);

// --- what the machine asks of the module
@interface RDLCodeModule (RDLMachine)
// NO while the module's variables are not yet set up.
- (BOOL)loadVariableAt:(NSInteger)index value:(id *)value scope:(RDLEvalScope *)scope;
// Converted to the variable's type; returns what was stored.
- (id)storeVariableAt:(NSInteger)index value:(id)value scope:(RDLEvalScope *)scope;
@end
