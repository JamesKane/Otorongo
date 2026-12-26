<!-- SPDX-License-Identifier: BSD-2-Clause -->

# AppKit: controls and containers

Status: partly built

Part of the description of [AppKit](appkit.md): controls and cells, every control class, scroll views, table and
outline views, the browser, split views and tab views. Sources are in
`Packages/otorongo-appkit/Sources/AppKit`. Every control is drawn from parts of the Aqua theme
([appearance](appearance.md)); a part that was checked against a Mac OS X 10.2 screen is called *verified* here,
and one that has no such screen *composed* ([reference screens](../dev/reference-screens.md)).

## 1. Controls and cells

A control is a view that owns a cell (`NSControl.swift`). The cell (`NSCell`, `NSActionCell`) holds the value and
state and draws; the control takes the events and sends the action.

- **Values** forward from the control to its cell with Cocoa's conversions: `objectValue`, `stringValue`,
  `doubleValue`, `floatValue`, `integerValue`, `intValue`. `doubleValue` reads a string's leading number; a whole
  number prints without a fraction. `takeDoubleValueFrom(_:)`, `takeIntValueFrom(_:)` and
  `takeStringValueFrom(_:)` copy another control's value.
- **Target and action.** `sendAction(_:to:)` sends to the target, unchecked, or with no target up the responder
  chain ([AppKit](appkit.md) §6). `isContinuous` sends while the value changes.
- **State**: `isEnabled`, `state` and `allowsMixedState`, `tag`, `font`, `alignment`, `controlSize`.
- **Controls are flipped**, as in Cocoa.
- `cellClass` names the cell a control makes; `sizeToFit()` sizes the control to its cell's `cellSize`.
- Editing notifications (`textDidBeginEditingNotification`, `textDidChangeNotification`,
  `textDidEndEditingNotification`) and `NSControlTextEditingDelegate` serve text fields.
- **Control sizes.** Regular is the verified size. `.small` has parts of its own for the push button and the
  pop-up button; other controls, and `.mini`, draw the regular parts.

A cell has no `NSFormatter`, no `lineBreakMode` or truncation setting, no attributed value, and no
`trackMouse(with:in:of:untilMouseUp:)`: a control tracks the mouse in its own `mouseDown`, `mouseDragged` and
`mouseUp`.

## 2. The control classes

| Class | What it does | Missing or different, against Jaguar's |
|---|---|---|
| `NSButton`, `NSButtonCell` | Push buttons, checkboxes, radio buttons and toggles (`setButtonType(_:)`: momentary, push-on-push-off, toggle, switch, radio, on-off). Title, image, key equivalent with modifier mask, `performClick(_:)`. A button whose key equivalent is Return is the default button and is drawn blue; one whose equivalent is Escape is the cancel button. A press dragged off the button before release cancels. A push button's frame taller than its 23-px bezel (Cocoa's 32-point frame) centres the bezel and insets it 6 points each side | **The default button does not pulse** (the theme's part has one frame). Radio buttons group by sharing a superview and an action (the rule of 10.8), because `NSMatrix` does not exist. Of the bezel styles only rounded and disclosure have a look of their own. No `alternateTitle`, `alternateImage`, `imagePosition`, sound, or attributed title |
| `NSTextField`, `NSTextFieldCell` | Labels, selectable and editable fields. Bezel, background, text colour, placeholder. Editing through a field editor ([The text classes](appkit-text.md) §5). Return ends editing and sends the action, or, when the field has none, goes to the default button; Tab and Shift-Tab end editing and move along the key-view loop; Escape goes to the cancel button. Cut, Copy, Paste, Delete, Select All, Undo and Redo, with their menu validation | Plain text only on the pasteboard. No formatter, no `allowsEditingTextAttributes`, no multi-line wrapping field, no `delegate` vetoes (`control(_:textShouldEndEditing:)` and its kin) |
| `NSSecureTextField` | A field that shows bullets. Cut and Copy are never enabled | One bullet for each UTF-16 unit |
| `NSSearchField`, `NSSearchFieldCell` | A text field with round ends that sends its action as the text changes: at once (`sendsSearchStringImmediately`), after 0.3 s, or only on Return (`sendsWholeSearchString`) | Jaguar has no such control: its look is the Finder toolbar's field. No search or cancel buttons, recent searches or menu template. Escape does not clear it. The delay and the focus ring are unverified |
| `NSPopUpButton`, `NSPopUpButtonCell` | A pop-up list shows the selected item's title and opens with that item over the button, checked. A pull-down (`pullsDown`) shows its first item as its title, never selects it, and opens below the button with that item hidden. Items by title, index and tag; a settable `menu` (its items are copied). A choice selects the item and sends the button's action | No `autoenablesItems` on the button, no `preferredEdge`, no item images in the button's face |
| `NSSlider`, `NSSliderCell` | Horizontal, or vertical when taller than wide. Minimum, maximum, tick marks below the track, `allowsTickMarkValuesOnly`, continuous sending | Tick marks above the track are not offered. The vertical slider is the horizontal part turned a quarter (composed). No circular slider, no `altIncrementValue`, no title |
| `NSStepper` | The upper half steps up and the lower half down by `increment`; held, it repeats (`autorepeat`); `valueWraps` wraps, else the value is clamped | A press darkens the whole control: no half-pressed look |
| `NSProgressIndicator` | A determinate bar (`minValue`, `maxValue`, `doubleValue`, `increment(by:)`) and an indeterminate barber pole that animates between `startAnimation(_:)` and `stopAnimation(_:)` | **The spinning style is not built**: `.spinning` draws the indeterminate bar. `usesThreadedAnimation` is stored: animation runs on the main thread. The barber pole is composed |
| `NSColorWell` | A bevelled square holding a colour. A click makes it active and shows the colour panel; an active well takes the panel's colour and posts `colorDidChangeNotification` | Composed from the push button's bezel. No dragging of colours into or out of a well |
| `NSSegmentedControl` | Segments with labels or images, widths, tags, enablement, and the tracking modes select-one, select-any and momentary. A momentary control sends its action at the press and again at the release with `selectedSegment` -1; a continuous momentary one also repeats while held on the segment (0.3 s, then every 0.05 s) | Later than 10.2; drawn as Jaguar's Finder view switch. No menus on segments, tool tips, styles or keyboard use. The momentary accelerator tracks as momentary. An index outside the segments is ignored (Apple's raises) |
| `NSImageView` | An image in a frame ([Windows, views and panels](appkit-windows.md) §8) | No editing, frame styles or animation |
| `NSBox` | A separator line (horizontal or vertical), or a titled box whose content view sits inside its border. `title`, `titleFont`, `titlePosition`, `borderType`, `contentViewMargins`, `sizeToFit()` | The titled box is composed: Jaguar's panes in the references use separators |
| `NSScroller` | §3 | |
| `NSTableView`, `NSOutlineView`, `NSBrowser` | §4, §5, §6 | |

Not built at all: `NSMatrix`, `NSForm`, `NSComboBox`, the bevel button's own look, the disclosure-triangle
button as a separate control, `NSLevelIndicator`, `NSDatePicker`, `NSTokenField`, `NSPathControl`.

## 3. Scroll views

`NSScrollView`, `NSClipView` and `NSScroller` (`NSScrollView.swift`, `NSClipView.swift`, `NSScroller.swift`).

- **The clip view** is the window onto the document view. Scrolling moves its bounds origin. It is flipped when
  its document is, so a flipped document starts at the top and any other at the bottom. `scroll(to:)` goes where
  it is told; scrolling a person asks for (the wheel, the scrollers, `NSView.scroll(_:)`) is kept within the
  document by `constrainBoundsRect(_:)`. `autoscroll(with:)` scrolls during a drag.
- **The scrollers** take their own room: the vertical one at the right, the horizontal one at the bottom, and a
  blank square where they meet. `hasVerticalScroller`, `hasHorizontalScroller`, `autohidesScrollers`.
- **A scroller** is Jaguar's: 15 points across, both arrows together at the far end. The channel takes all but
  the last 32 points, then two arrow boxes of 16. A scroller with nothing to scroll is an empty channel. The
  thumb's length is the visible proportion, 18 points at least. A press in the channel pages; a held arrow
  repeats.
- **Amounts**: `lineScroll` and `pageScroll` (and the horizontal and vertical forms) start at 10. The wheel
  scrolls by the event's `scrollingDeltaX/Y`.
- **Borders**: none by default; line; bezel and groove are both drawn as the list frame.
- **A table as the document** has its header view above the clip view, following it sideways, and the table's
  corner view over the vertical scroller.
- **Rulers**: `hasHorizontalRuler`, `rulersVisible`, `horizontalRulerView`, `toggleRuler(_:)`
  ([The text classes](appkit-text.md) §8).
- `leavesRoomForGrowBox` (SPI) shortens the vertical scroller above the window's grow box and draws the corner,
  for a scroll view that reaches the window's lower right.

Limits:

- Scrolling redraws the window: there is no copy-on-scroll ([Windows, views and panels](appkit-windows.md) §7.2).
- `trackKnob(with:)` starts a drag and returns; the drag's own events carry it on.
- A pressed arrow looks as an unpressed one. The corner between two scrollers is drawn white.
- No `scrollerStyle`, `contentSize(forFrameSize:…)`, live-scroll notifications, `drawKnob()`, elasticity,
  magnification or vertical ruler.
- Unverified: the default amounts, that the scroll view is flipped, the least thumb length and the repeat
  timings.

## 4. Table views

`NSTableView`, `NSTableColumn`, `NSTableHeaderView`, `NSTableHeaderCell` and `NSTableCellView`
(`NSTableView.swift` and its neighbours).

### 4.1 Rows and cells

Rows are numbers and all have one height (`rowHeight`, 16 by default, with `intercellSpacing` of 3 by 2). One row
structure serves cell-based and view-based tables, cell by cell:

- For each row and column that shows, the table asks the delegate once for a view
  (`tableView(_:viewFor:row:)`) and keeps it while the row shows. `makeView(withIdentifier:owner:)` reuses views.
- A nil answer, the default, means the cell is drawn: the data cell (`tableView(_:dataCellFor:row:)`, else the
  column's `dataCell`) given the data source's `tableView(_:objectValueFor:row:)`, after
  `tableView(_:willDisplayCell:for:row:)`.
- Only rows that show have views or are asked for values.
- A view that conforms to `NSTableCellValueReceiving` (every `NSControl` and `NSTableCellView`) is given the
  row's object value. An `NSTableCellView` has `textField` and `imageView`, and passes the row's selected state
  on as a background style, so text on the selection is white unless it was given a colour of its own.

### 4.2 Selection and actions

- A click selects a row; Command-click toggles one and Shift-click extends, with `allowsMultipleSelection`;
  the up and down arrows move the selection, with Shift extending. The delegate may refuse
  (`selectionShouldChange(in:)`, `tableView(_:shouldSelectRow:)`) and is told
  (`tableViewSelectionDidChange(_:)`, the notification).
- `selectRowIndexes(_:byExtendingSelection:)`, `selectedRow`, `selectedRowIndexes`, `deselectRow(_:)`,
  `selectAll(_:)`, `deselectAll(_:)`, `allowsEmptySelection`.
- A click sends the action with `clickedRow` and `clickedColumn`; a second click sends `doubleAction` alone.
  `clickedRow` is -1 if a reload removed the row before the release.
- A click on a text field in a cell view that has nothing to edit goes to the table, so the row is selected and
  the actions are sent.
- `reloadData()` keeps the selection of the rows that are still there.

### 4.3 Columns and the header

`NSTableColumn` has an identifier, a title, a width with a minimum and maximum, `isHidden`, a header cell and a
data cell. The header view draws each column's title and divider. A click on a header whose column has a
`sortDescriptorPrototype` sets the table's `sortDescriptors` (a second click reverses it), shows the sort
triangle, and tells the data source (`tableView(_:sortDescriptorsDidChange:)`), then the delegate
(`tableView(_:didClick:)`, `tableView(_:mouseDownInHeaderOf:)`). `sizeLastColumnToFit()` widens the last column.

### 4.4 Dragging rows

A press that moves more than a few points asks the data source for a pasteboard writer for each dragged row
(`tableView(_:pasteboardWriterForRow:)`): the selected rows when the press is on one of them, else that row.
With no writer the drag selects rows. A data source without that method may have the older
`tableView(_:writeRowsWith:to:)`. The image is the row's cell view's `draggingImageComponents`.

As a destination the table proposes a drop on a row from the row's middle half and between rows from its
quarters, asks `tableView(_:validateDrop:proposedRow:proposedDropOperation:)` (which may retarget with
`setDropRow(_:dropOperation:)`), marks the place, and on the drop calls `tableView(_:acceptDrop:row:dropOperation:)`.
Rows drag only within the application unless `setDraggingSourceOperationMask(_:forLocal:)` says otherwise.
`draggingDestinationFeedbackStyle` `.none` hides the mark; the other styles look alike.

### 4.5 Look

White paper without stripes unless `usesAlternatingRowBackgroundColors`. The selection is grey where the table
does not have the keyboard and blue with white text where it does. Selected rows that touch are drawn joined.

### 4.6 Limits

- **Not built:** editing a cell in place, rows of different heights, row views, resizing or moving columns by
  dragging, column selection, type select, a contextual menu, grid lines, autosaving columns, inserting, removing
  and moving rows with animation.
- **Keys:** only the up and down arrows. Home, End, the page keys and Return do nothing.
- Rows are counted when the data source is set, not at first display: an application that fills its model
  afterwards calls `reloadData()`.
- `selectAll(_:)` makes and asks about every row, however many.
- A column can be added twice, or to two tables; nothing refuses it.
- `NSTableColumn` is not an `NSUserInterfaceItemIdentification` (its identifier is not optional).
- A delegate or data source method that the protocols do not declare compiles and is never called: among those
  likely to be written, `tableView(_:heightOfRow:)`, `selectionIndexesForProposedSelection`, `shouldEdit`,
  `isGroupRow`, `rowViewForRow`, `tableViewSelectionIsChanging(_:)`.
- `NSSortDescriptor` has key paths only on this Foundation.
- Unverified: the blue selection, the look of several selected rows, the descending sort triangle, the default
  spacing, and which modifier does what.

## 5. Outline views

`NSOutlineView` (`NSOutlineView.swift`) is a table whose rows are the items of a tree. Its data source and
delegate protocols refine the table's.

- **Children are asked for lazily**: when an item is first shown expanded, and again after it has been collapsed
  or reloaded. So `expandItem(_:)` does nothing for an item under one that was never expanded, or collapsed
  since; expand from the top, or with `expandItem(_:expandChildren:)`.
- **What an item is.** An item that is `Hashable` is known by its value: an equal one given again is the same
  item and stays expanded (every `NSObject` is `Hashable` by `isEqual(_:)`). Any other object is itself, by
  identity. A value that is neither traps, so a `[String: Any]` or `[Any]` tree is wrapped in a class. An item's
  hash must not change while the outline holds it, and each item should be in the tree once.
- **Expanding**: a click on the disclosure triangle, → and ← on the selected row, with Option taking the
  children along. The delegate is asked (`outlineView(_:shouldExpandItem:)`, `shouldCollapseItem`) and told
  (will and did expand and collapse, with the notifications).
- `item(atRow:)`, `row(forItem:)`, `parent(forItem:)`, `level(forItem:)`, `level(forRow:)`,
  `childIndex(forItem:)`, `isExpandable(_:)`, `isItemExpanded(_:)`, `reloadItem(_:reloadChildren:)`,
  `outlineTableColumn` (the first column when none is set), `indentationPerLevel` (16).
- A reload from inside one of the outline's own questions or notifications starts the tree afresh; what was being
  made of the old one is dropped.
- **Dragging** is the table's, by items: `outlineView(_:pasteboardWriterForItem:)`,
  `outlineView(_:validateDrop:proposedItem:proposedChildIndex:)`, `outlineView(_:acceptDrop:item:childIndex:)`,
  `setDropItem(_:dropChildIndex:)`, `NSOutlineViewDropOnItemIndex`.

Limits: expanded items that have left the data source are held across reloads, and an equal item that comes back
is expanded. A drop can only be at the level of the row under the pointer. A drag that rests over an item does
not open it or scroll. `reloadData()` keeps the selection by row number. Unverified: `indentationPerLevel`, that
the delegate is asked before every expansion, Option's effect, and the notifications' name strings.

## 6. The browser

`NSBrowser` (`NSBrowser.swift`) is Jaguar's column view: columns of 18-px rows, 190 px wide, each with a 15-px
scroller channel at its right.

- The data comes from the item-based delegate (`NSBrowserDelegate`): the number of children of an item, each
  child, whether an item is a leaf, what to show for it, its image, whether it is enabled, and an optional
  preview view for a chosen leaf, shown as a last column.
- A selected row is blue in the column that has the keys and grey in the columns before it. An item with
  children has an arrow at its right.
- Keys: ↑ and ↓ step in the column, ← and → go to the neighbouring column, Return or Enter sends the double
  action. A click selects; a double click sends `doubleAction`.
- `path()`, `path(toColumn:)`, `setPath(_:)`, `pathSeparator`, `selectedItem`, `selectedRow(inColumn:)`,
  `selectRow(_:inColumn:)`, `reloadColumn(_:)`, `loadColumnZero()`, `columnWidth`, `rowHeight`, the visible
  column numbers, and scrolling a column or row into view. Each column's scroll offset is kept across a resize.

Not built: the matrix-based delegate and `NSBrowserCell`, multiple selection, column titles, drag and drop, and
dragging the column-resize grip (it is drawn and does nothing). Columns scroll sideways as a whole, by whole
columns.

## 7. Split views

`NSSplitView` (`NSSplitView.swift`) arranges panes along one axis with a divider between each pair. `isVertical`
is Cocoa's: the dividers are vertical lines and the panes side by side.

- `dividerStyle`: thin is one pixel; thick and pane-splitter are an 8-px bar with a dimple (composed).
- A drag moves a divider, within the delegate's constraints (`constrainMinCoordinate`, `constrainMaxCoordinate`,
  `constrainSplitPosition`) and `minimumPaneLength`. A pane the delegate allows
  (`splitView(_:canCollapseSubview:)`) collapses when dragged past half its minimum.
- `setPosition(_:ofDividerAt:)`, `adjustSubviews()`, `isSubviewCollapsed(_:)`, `rectOfDivider(at:)`, and the
  will and did resize notifications and delegate methods.

Not built: autosaving positions, the collapse animation, holding priorities, and
`splitView(_:resizeSubviewsWithOldSize:)`.

## 8. Tab views

`NSTabView` and `NSTabViewItem` (`NSTabView.swift`). Tabs sit centred above the pane, 23 px tall, side by side;
the selected one opens into the pane's band. A tab is as wide as its label plus 12 px each side.

- Items by index and identifier; `selectTabViewItem(_:)` and its forms; first, last, next and previous; the
  delegate's `tabView(_:shouldSelect:)`, `willSelect`, `didSelect` and
  `tabViewDidChangeNumberOfTabViewItems(_:)`; `contentRect`, `minimumSize`, `initialFirstResponder` of an item.
- `tabViewType`: top tabs, or no tabs with a bezel, a line or no border.

Limits: the bottom, left and right tab types are drawn as top tabs. Tabs cannot be chosen from the keyboard. With
the system font's metrics in place of Lucida Grande's a tab is 1 to 3 px off Jaguar's width.

## 9. Limits

Besides the limits given with each class above:

- Small and mini control sizes are unverified where they draw at all (§1).
- No control has a tool tip, and none is reachable by accessibility.
- The caret blinks every 0.53 s and the default button is still; neither has a moving reference.
- A disabled menu item's grey, the focus ring of a search field and a pressed segment's look are unverified.
