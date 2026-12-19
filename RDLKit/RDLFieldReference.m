/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLExpression.h"

static NSString *const kRDLExpressionMark = @"=";
static NSString *const kRDLValueProperty = @"Value";
static NSString *const kRDLExpressionPlaceholder = @"\u00ABExpr\u00BB";

static RDLExprNode *RDLRootOf(RDLValue *value) {
  if (value == nil)
    return nil;
  if (value.isExpression)
    return value.expression.root;
  if ([value.literal length] == 0)
    return nil;
  return [RDLExpr expressionWithSource:[kRDLExpressionMark stringByAppendingString:value.literal]].root;
}

static BOOL RDLIsFieldValue(RDLExprNode *node) {
  return node.kind == RDLExprNodeKindField && [node.name length] &&
         ([node.prop length] == 0 || [node.prop caseInsensitiveCompare:kRDLValueProperty] == NSOrderedSame);
}

// nil when `node` is not a call of one argument that is a field.
static RDLExprNode *RDLCallOfField(RDLExprNode *node) {
  if (node.kind != RDLExprNodeKindCall || [node.args count] == 0 || !RDLIsFieldValue(node.args[0]))
    return nil;
  if ([node.args count] > 2 || ([node.args count] == 2 && node.args[1].kind != RDLExprNodeKindLiteral))
    return nil;
  return node;
}

@implementation RDLValue (RDLFieldReferences)

+ (NSString *)referenceToField:(NSString *)field {
  return [field length] ? [NSString stringWithFormat:@"Fields!%@.%@", field, kRDLValueProperty] : nil;
}

+ (NSString *)sourceReadingField:(NSString *)field {
  NSString *reference = [self referenceToField:field];
  return reference ? [kRDLExpressionMark stringByAppendingString:reference] : nil;
}

+ (instancetype)valueReadingField:(NSString *)field {
  return [self valueWithSource:[self sourceReadingField:field]];
}

+ (NSString *)sourceAggregating:(NSString *)function field:(NSString *)field {
  return [self sourceAggregating:function field:field scope:nil];
}

+ (NSString *)sourceAggregating:(NSString *)function field:(NSString *)field scope:(NSString *)scope {
  NSString *reference = [self referenceToField:field];
  if (reference == nil || [function length] == 0)
    return nil;
  if ([scope length] == 0)
    return [NSString stringWithFormat:@"%@%@(%@)", kRDLExpressionMark, function, reference];
  NSString *quoted = [scope stringByReplacingOccurrencesOfString:@"\"" withString:@"\"\""];
  return [NSString stringWithFormat:@"%@%@(%@, \"%@\")", kRDLExpressionMark, function, reference, quoted];
}

+ (instancetype)valueAggregating:(NSString *)function field:(NSString *)field {
  return [self valueWithSource:[self sourceAggregating:function field:field]];
}

- (NSString *)fieldRead {
  RDLExprNode *root = RDLRootOf(self);
  if (RDLIsFieldValue(root))
    return root.name;
  return RDLCallOfField(root).args[0].name;
}

- (NSString *)aggregateFunction {
  return RDLCallOfField(RDLRootOf(self)).name;
}

+ (NSString *)fieldReadBySource:(NSString *)source {
  return [[self valueWithSource:source] fieldRead];
}

- (NSString *)placeholder {
  if (!self.isExpression)
    return self.literal ?: @"";
  RDLExprNode *root = self.expression.parsedCompletely ? self.expression.root : nil;
  BOOL readsValue = [root.prop length] == 0 || [root.prop caseInsensitiveCompare:kRDLValueProperty] == NSOrderedSame;
  if (RDLIsFieldValue(root))
    return [NSString stringWithFormat:@"[%@]", root.name];
  if (root.kind == RDLExprNodeKindParameter && [root.name length] && readsValue)
    return [NSString stringWithFormat:@"[@%@]", root.name];
  if ((root.kind == RDLExprNodeKindGlobal || root.kind == RDLExprNodeKindUser) && [root.name length])
    return [NSString stringWithFormat:@"[&%@]", root.name];
  RDLExprNode *call = RDLCallOfField(root);
  if (call != nil)
    return [NSString stringWithFormat:@"[%@(%@)]", call.name, call.args[0].name];
  return kRDLExpressionPlaceholder;
}

@end
