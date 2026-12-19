/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// State and helpers shared by RDLEditor.m and its categories.
#import "RDLTablixStructure.h"
#import "RDLEditor.h"
#import "RDLItemFactory.h"
#import "RDLPlainTextEdit.h"
#import "RDLSortEditor.h"
#import "RDLVariablesEditor.h"
#import "RDLChange.h"
#import "RDLKit.h"
#import "RDLDocument.h"
#import "RDLRichTextCodec.h"

extern NSString *const kRDLEditActionName;

BOOL RDLValuesEqual(id a, id b);
NSMutableArray *RDLContainerIn(NSMutableArray *items, RDLItem *target);
void RDLRenameDataSetInItems(NSArray *items, NSString *from, NSString *to);

@interface RDLEditor () {
@package
  NSInteger _groupDepth;
  NSInteger _coalescingDepth;
  RDLChange *_heldChange;
  // Keys already inverted in the open group, so a drag records one inverse.
  NSMutableSet *_groupRegistered;
  // The group reaches the undo manager with its first inverse, so a no-op group isn't an empty undo step.
  BOOL _groupOpened;
  NSString *_groupName;
  // Items a tablix restore removed, by name, for a later restore to put back.
  NSMutableDictionary<NSString *, RDLItem *> *_retiredItems;
}
@end

@interface RDLEditor (RDLEditorInternal)
- (NSUndoManager *)undo;
- (RDLEditor *)undoProxy;
- (BOOL)hasRegisteredInverseFor:(id)object token:(NSString *)token;
- (BOOL)shouldRegisterInverseFor:(id)object token:(NSString *)token;
- (void)noteChange:(RDLChange *)change;
- (void)restoreReportFromSource:(NSString *)source;
- (void)takeReport:(RDLReport *)report undoingTo:(NSString *)before action:(NSString *)action;
- (void)replaceValueAtSite:(RDLReferenceSite *)site with:(id)value;
- (void)fitBodyWidth;
- (BOOL)changeStructureOfTablix:(RDLTablix *)tablix action:(NSString *)action change:(BOOL (^)(void))change;
- (void)setItem:(RDLItem *)item inCellAtRow:(NSUInteger)row column:(NSUInteger)column corner:(BOOL)corner ofTablix:(RDLTablix *)tablix;
- (BOOL)changeChart:(RDLChart *)chart action:(NSString *)action change:(void (^)(void))change;
- (void)restoreChart:(RDLChart *)chart fromXML:(NSString *)xml;
- (void)restoreStructureOfTablix:(RDLTablix *)tablix fromXML:(NSString *)xml;
@end
