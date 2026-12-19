/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Drives the running designer with NSEvents posted to its own queue; app classes are found by name, since GNUstep's executable does not export them.
#import <AppKit/AppKit.h>

#define RDLUIClass(name) NSClassFromString(@#name)

// $RDL_UI_ARTIFACTS, or RDLDesignerUITests in the temporary directory.
NSString *RDLUIArtifactsDirectory(void);

#pragma mark - Time

void RDLUIPump(NSTimeInterval seconds);

BOOL RDLUIWaitFor(NSTimeInterval timeout, BOOL (^condition)(void));

#pragma mark - Mouse

// `point` in `view`'s coordinates; `clicks` 2 is a double click.
void RDLUIClickAt(NSView *view, NSPoint point, NSUInteger clicks, NSEventModifierFlags flags);
void RDLUIClick(NSView *view);
void RDLUIDrag(NSView *view, NSPoint from, NSPoint to, NSUInteger steps, NSEventModifierFlags flags);
NSMenu *RDLUIContextMenu(NSView *view, NSPoint point);

#pragma mark - Keyboard

// All queued before any is handled, as a keyboard does.
void RDLUIType(NSString *text);
void RDLUITypeInWindow(NSWindow *window, NSString *text);
void RDLUIKey(unichar character, NSEventModifierFlags flags);
void RDLUIKeyInWindow(NSWindow *window, unichar character, NSEventModifierFlags flags);

#pragma mark - Menus

// `path` is titles joined by " > " ("Edit > Align > Left Edges").
NSMenuItem *RDLUIMenuItem(NSString *path);
// NO when the item is disabled or missing.
BOOL RDLUIMenu(NSString *path);
BOOL RDLUIChooseInMenu(NSMenu *menu, NSString *title);
BOOL RDLUIChoosePopUp(NSPopUpButton *popUp, NSString *title);

#pragma mark - Finding things

id RDLUIFindView(NSView *root, Class cls, BOOL (^match)(id view));
NSButton *RDLUIButton(NSView *root, NSString *title);
// Not menus or this suite's own.
NSArray<NSWindow *> *RDLUIWindows(void);
NSWindow *RDLUIWindowTitled(NSString *title);
NSWindow *RDLUIWindowOf(NSString *controllerClass);

#pragma mark - Panels

// A handler not run by the end of the test fails it, as does a modal session nothing was queued for.
void RDLUIWhenModal(void (^handler)(NSWindow *panel));
NSArray<NSString *> *RDLUITakePanelProblems(void);
BOOL RDLUIClickButtonIn(NSWindow *panel, NSArray<NSString *> *titles);

void RDLUIAnswerFilePanel(NSURL *url);

#pragma mark - Pictures

NSArray<NSString *> *RDLUISnapshot(NSString *name);

// Labels may run past their own frames; text that does not fit is reported only where the control clips it.
NSArray<NSString *> *RDLUILayoutProblems(NSWindow *window);

#pragma mark - Set up

void RDLUIInstall(void);
