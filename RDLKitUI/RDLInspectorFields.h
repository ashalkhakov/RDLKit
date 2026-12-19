// Inspector field bindings: one declaration drives both model-to-control and control-to-model.
#import <AppKit/AppKit.h>

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

@class RDLBand;
@class RDLEditor;
@class RDLItem;
@class RDLReport;

// "PercentStacked" -> "Percent stacked".
RDLKITUI_EXPORT NSString *RDLWordsOfName(NSString *name);

// White for nothing, Transparent or an expression, which the field beside the well spells out.
RDLKITUI_EXPORT void RDLShowColorInWell(NSColorWell *well, NSString *color);
// As RDL writes it.
RDLKITUI_EXPORT NSString *RDLColorChosenInWell(NSColorWell *well);

typedef NS_ENUM(NSInteger, RDLFieldScope) {
  RDLFieldScopeItem = 0,
  RDLFieldScopeBand,
  RDLFieldScopeReport
};

typedef NS_ENUM(NSInteger, RDLFieldKind) {
  // Empty writes nil, removing the property rather than storing "".
  RDLFieldKindText = 0,
  // Inches, shown to three decimals.
  RDLFieldKindNumber,
  // Never below zero.
  RDLFieldKindInteger,
  // With its unit ("10pt", "0.5in"), bound to an RDLLength.
  RDLFieldKindLength,
  RDLFieldKindPopUpTitle,
  // Index maps into `values`.
  RDLFieldKindPopUpIndex,
  // Literal at the key path, expression under `expressions` (style.color / style.expressions.color); exactly one is set.
  RDLFieldKindTextOrExpression,
  // As above, but the literal is an RDLLength.
  RDLFieldKindLengthOrExpression,
  // An RDLValue: constant or expression in one object.
  RDLFieldKindValue,
  // Over an RDL colour string.
  RDLFieldKindColor,
  // `values` holds what off and on mean, in that order.
  RDLFieldKindCheck
};

@interface RDLFieldBinding : NSObject
@property (nonatomic, strong) NSControl *control;
@property (nonatomic, copy) NSString *keyPath;
@property (nonatomic, assign) RDLFieldScope scope;
@property (nonatomic, assign) RDLFieldKind kind;
// RDLFieldKindPopUpIndex: the model value for each menu index.
@property (nonatomic, copy) NSArray *values;
// Shown when the model value is empty; never written back.
@property (nonatomic, copy) NSString *placeholder;
@end

@interface RDLFieldBindings : NSObject
- (void)bind:(NSControl *)control
     keyPath:(NSString *)keyPath
       scope:(RDLFieldScope)scope
        kind:(RDLFieldKind)kind;
- (void)bind:(NSControl *)control
     keyPath:(NSString *)keyPath
       scope:(RDLFieldScope)scope
        kind:(RDLFieldKind)kind
      values:(NSArray *)values
 placeholder:(NSString *)placeholder;

// A nil target leaves that scope's controls alone.
- (void)fillFromItem:(RDLItem *)item band:(RDLBand *)band report:(RDLReport *)report;

// Through the editor, so it undoes. NO when `control` is not bound.
- (BOOL)applyControl:(id)control
              editor:(RDLEditor *)editor
                item:(RDLItem *)item
             bandKey:(NSString *)bandKey;
@end
