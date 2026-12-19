/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <AppKit/AppKit.h>
#import "RDLKit.h"
#import "RDLTablixStructure.h"

@class RDLEditingContext;

// Report Builder's Row Groups / Column Groups pane; edits go through RDLEditor's group operations.
@interface RDLGroupsView : NSView <NSOutlineViewDataSource>
- (instancetype)initWithFrame:(NSRect)frame context:(RDLEditingContext *)context;
@property (nonatomic, strong) RDLEditingContext *context;

// nil when the selection is elsewhere.
@property (nonatomic, readonly, strong) RDLTablix *tablix;
@property (nonatomic, readonly, copy) NSString *heading;
// nil and Unspecified when a heading row is selected, meaning a top-level group.
@property (nonatomic, readonly, strong) RDLTablixMember *selectedGroup;
@property (nonatomic, readonly) RDLTablixAxis selectedAxis;
// Includes the details group, as Report Builder shows it.
- (NSArray<RDLTablixMember *> *)groupsOnAxis:(RDLTablixAxis)axis;
// Outermost first, each followed by its children: the order re-nesting counts in.
- (NSArray<RDLTablixMember *> *)allGroupsOnAxis:(RDLTablixAxis)axis;
// NO when the group is not in this tablix.
- (BOOL)selectGroup:(RDLTablixMember *)group axis:(RDLTablixAxis)axis;
// Where a top-level group is added from.
- (void)selectAxis:(RDLTablixAxis)axis;

- (void)reload;

// Asks for the grouping unless `expression` is given (so checks can skip the panel).
- (RDLTablixMember *)addGroupWithExpression:(NSString *)expression
                                  placement:(RDLGroupPlacement)placement;
- (void)addGroup:(id)sender;       // inside the group picked out, or top level
- (void)addAdjacentGroup:(id)sender;  // beside it
// deleteGroup: keeps the rows or columns; the other removes them with the group.
- (void)deleteGroup:(id)sender;
- (void)deleteGroupAndLines:(id)sender;
- (void)editGroup:(id)sender;
// The menu item carries the placement, the field (unless "Expression…") and the total's side.
- (void)addGroupFromMenu:(NSMenuItem *)sender;
- (void)addTotalFromMenu:(NSMenuItem *)sender;
@end
