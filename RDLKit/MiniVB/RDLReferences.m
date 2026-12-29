/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLRuntimeLibrary.h"

static id RDLEvaluateField(RDLEvalScope *scope, RDLExprNode *node) {
  NSString *name = node.name;
  BOOL missing = [node.prop caseInsensitiveCompare:@"IsMissing"] == NSOrderedSame;
  if (scope.row == nil)
    return missing ? RDLYes(YES) : nil;
  // Memoized on the node: this runs once per row. Keyed by DataField, not Name, which can differ.
  RDLField *field = [scope.dataSet fieldNamed:name];
  id v = [node valueFromRow:scope.row
                          key:([scope.dataSet rowKeyForFieldNamed:name] ?: name)];
  if (v == nil && [field isCalculated])
    v = [field.value evaluateInScope:scope];
  if (missing)
    return RDLYes(v == nil);
  if ([v isKindOfClass:[NSNumber class]] && !RDLNumberIsBoolean(v))
    v = [RDLNumber numberWithFoundationNumber:v];
  RDLNumericType carried = RDLNumericTypeUnspecified;
  RDLConversionTarget declared = RDLConversionTargetOfFieldType(field.dataType, &carried);
  BOOL typed = declared != RDLConversionTargetUnspecified || field.dataType == RDLFieldDataTypeDateTime ||
               field.dataType == RDLFieldDataTypeBoolean;
  // An empty value in a typed column is Nothing, as a data extension's DBNull would be; a String field's "" stays a string.
  if (v == [NSNull null] || (typed && [v isKindOfClass:[NSString class]] && [(NSString *)v length] == 0))
    return nil;
  // Converted to the declared type as SSRS does: "12" in an Integer field is 12, text that does not convert is #Error.
  if (field.dataType == RDLFieldDataTypeDateTime && [v isKindOfClass:[NSString class]] && !RDLIsNothing(v))
    return RDLConvertToDate(v);
  if (field.dataType == RDLFieldDataTypeBoolean && !RDLIsNothing(v) && !RDLNumberIsBoolean(v))
    return RDLBooleanOperand(v);
  if (field.dataType == RDLFieldDataTypeString && !RDLIsNothing(v) && ![v isKindOfClass:[NSString class]])
    return RDLStr(v);
  if (declared == RDLConversionTargetUnspecified || RDLIsNothing(v) || RDLNumericTypeOfValue(v) == carried)
    return v;
  return RDLValueConvertedTo(v, declared);
}

static RDLParameterValues *RDLParametersOfScope(RDLEvalScope *scope) {
  if (scope.parameterValues == nil && scope.report != nil) {
    RDLRenderEnvironment *environment = [[RDLRenderEnvironment alloc] init];
    environment.userLanguage = scope.userLanguage;
    environment.userID = scope.userID;
    environment.renderFormat = scope.renderFormat;
    scope.parameterValues = [[RDLParameterValues alloc] initWithReport:scope.report
                                                              supplied:scope.paramValues
                                                           environment:environment];
  }
  return scope.parameterValues;
}

static id RDLParam(RDLEvalScope *scope, NSString *name, NSString *prop) {
  RDLParameterValue *parameter = [RDLParametersOfScope(scope) valueNamed:name];
  if (parameter == nil)
    return nil;
  if ([prop caseInsensitiveCompare:@"Label"] == NSOrderedSame)
    return parameter.parameter.multiValue ? parameter.labels : RDLOutOfCollection([parameter.labels firstObject]);
  if ([prop caseInsensitiveCompare:@"Count"] == NSOrderedSame)
    return RDLInt((int)([parameter.value isKindOfClass:[NSArray class]] ? [(NSArray *)parameter.value count]
                                                                                       : (parameter.value != nil ? 1 : 0)));
  if ([prop caseInsensitiveCompare:@"IsMultiValue"] == NSOrderedSame)
    return RDLYes(parameter.parameter.multiValue);
  return parameter.value;
}

@implementation RDLRenderFormatValue

- (NSString *)description {
  return _name;
}

@end

static id RDLGlobal(RDLEvalScope *scope, NSString *name) {
  NSString *n = [name lowercaseString];
  static NSSet<NSString *> *perPage;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    perPage = [NSSet setWithArray:@[ @"pagenumber", @"overallpagenumber", @"totalpages", @"overalltotalpages", @"pagename" ]];
  });
  if ([perPage containsObject:n])
    scope.pageGlobalReads.happened = YES;
  if ([n isEqualToString:@"pagenumber"])
    return RDLInt((int32_t)scope.pageNumber);
  if ([n isEqualToString:@"overallpagenumber"])
    return RDLInt((int32_t)(scope.overallPageNumber > 0 ? scope.overallPageNumber : scope.pageNumber));
  if ([n isEqualToString:@"totalpages"])
    return RDLInt((int32_t)scope.totalPages);
  if ([n isEqualToString:@"overalltotalpages"])
    return RDLInt((int32_t)(scope.overallTotalPages > 0 ? scope.overallTotalPages : scope.totalPages));
  if ([n isEqualToString:@"reportname"])
    return scope.report.name ?: @"";
  if ([n isEqualToString:@"executiontime"])
    return scope.executionTime ?: [NSDate date];
  if ([n isEqualToString:@"pagename"])
    return scope.pageName ?: @"";
  if ([n isEqualToString:@"renderformat"]) {
    RDLRenderFormatValue *format = [[RDLRenderFormatValue alloc] init];
    format.name = scope.renderFormat == RDLRenderFormatPDF    ? @"PDF"
                  : scope.renderFormat == RDLRenderFormatHTML ? @"HTML5"
                  : scope.renderFormat == RDLRenderFormatZPL  ? @"ZPL"
                                                              : @"RPL";
    format.interactive = scope.renderFormat != RDLRenderFormatPDF && scope.renderFormat != RDLRenderFormatZPL;
    return format;
  }
  // A local report has no report server or folder.
  return @"";
}

static id RDLUser(RDLEvalScope *scope, NSString *name) {
  NSString *n = [name lowercaseString];
  if ([n isEqualToString:@"userid"])
    return scope.userID.length ? scope.userID : NSUserName();
  if ([n isEqualToString:@"language"])
    return scope.userLanguage.length ? scope.userLanguage : RDLHostLanguage();
  return @"";
}

id RDLLoadReference(RDLOpcode opcode, RDLExprNode *node, RDLEvalScope *scope) {
  switch (opcode) {
  case RDLOpcodeLoadField:
    return RDLEvaluateField(scope, node);
  case RDLOpcodeLoadParameter:
    return RDLParam(scope, node.name, node.prop);
  case RDLOpcodeLoadGlobal:
    return RDLGlobal(scope, node.name);
  case RDLOpcodeLoadUser:
    return RDLUser(scope, node.name);
  case RDLOpcodeLoadReportItem:
    return RDLOutOfCollection(scope.reportItemValues[node.name ?: @""]);
  case RDLOpcodeLoadVariable:
    return RDLOutOfCollection(scope.variableValues[node.name ?: @""]);
  default:
    return nil;
  }
}
