# What iElectrodes 2 still owes

The toolbox author's own list, from the Teams channels, kept here so that it
does not live only in a chat. His words are quoted; everything in square
brackets or under "Where this stands" is this restructuring's note on them,
added 19 October 2026.

The restructuring itself - the three layers, the `.iel` format, the
processing history - is finished. What follows is the work the author asked
for on top of it, and none of it is blocked by the layer any more.

---

## Back end

> * Possibility to include/use different atlases (beyond FreeSurfer and
>   Harvard-Oxford)
> * When opening the toolbox, check the latest version (reuse old code or
>   improve)
> * Trim MRI and CT images to the brain only (some extra cm around is fine)
> * Make a full report of all localized electrodes in pdf file. Consider
>   making new planes for visualization, along the electrode axis, so all
>   contacts within an array can be visible.
> * Code cleaning and pruning

**Where this stands.**

- **Different atlases.** `ielec.loadAnatomy` reads a parcellation and
  `ielec.label` / `ielec.pointLabel` answer from it or from the MNI
  probabilistic atlas, chosen by `project.currentSpace`. A third atlas needs
  a third branch there and a way to say which one is meant - a cfg option
  rather than a space, probably. Nothing in the layer's shape is in the way.
- **The version check: done.** Improved rather than reused -
  `app/config/checkUpdates.m` now reads the published file by splitting lines
  instead of counting bytes, warns instead of falling silent on a version it
  cannot parse, and no longer throws out of the opening function on a short
  response. `docs/OPEN_QUESTIONS.md` item 47 has the measurements and the one
  constraint that remains.
- **Trimming the images: done.** `ielec.trimImages` cuts the MRI, the CT,
  the brain mask and the parcellation down to a box around everything the
  project holds, and moves each image-to-world transformation by the same
  amount. The question of whether a trim is stored or recomputed turned out
  not to arise: the `.iel` holds coordinates in millimetres, so moving the
  transformation leaves every one of them meaning the same place, and the
  smaller images are simply what is stored.

  Taking "to the brain" literally would have cut the brain. Measured on the
  example project, the pial surfaces reach outside the brain mask in every
  direction, so the box is the union of the mask, the surfaces, the
  contacts and the planned targets, plus a margin. That keeps 44 per cent
  of the example's volume - 43.8 MB down to 19.4 MB per volume, and the
  file from 44.8 MB to 35.6 MB.
- **The PDF report.** Not started, and the largest of these. The author sent
  a page of what he means: one depth electrode (HD 1-8) in four panels -
  axial, coronal, sagittal and a 3-D view - with each pair of contacts named
  anatomically beside it ("1-2. Cisterna ambiens y margen posterior
  unco-amigdalino", "3-4. Limite supero-anterior cabeza hipocampo"). The
  "new planes along the electrode axis" is the part that needs new geometry:
  a plane containing the electrode's trajectory, so every contact of an array
  shows in one image instead of appearing and disappearing across slices.
  `ielec.export` is where a report would be added; the labels it would print
  are what `ielec.label` already produces.
- **Code cleaning and pruning.** Continuous. `docs/OPEN_QUESTIONS.md` holds
  forty-seven findings, several of which are this: dead parameters, a
  duplicated `fieldOr` in twenty-seven files, pragmas suppressing messages
  that are no longer emitted.

---

## Front end

> Ideas for visualization: add a 2D plot in the 3D view, as for example in
> 3D slicer

The author sent a 3D Slicer screenshot for this: a rendered head with the
three slice planes cutting through it in the 3-D view, and the axial,
sagittal and coronal slices beside it as their own panels.

> Layouts
> * Classical for now seems very nice.
> * Clinical has nice buttons and rounded edges for figures.

One of Classical and Clinical becomes the default and the rest are offered as
options. Clinical's buttons were the ones liked; a dark version of it is the
reference for the dark theme.

> In general, one bright and one dark interface should be available

> Fixing 3d plots
> * For the thresholded voxels view, use a colormap (not gray anymore)
> * For 3D view, show surfaces, but not voxels.
> * New naming of elements in APP : ask Claude to check the naming of menus,
>   buttons, functions and plots. They should be clear and represent what
>   they actually do.

**Where this stands.**

- **The nine HTML mockups are out of date** against the author's note and
  need redrawing before the App Designer build, not after.
- **The Localization panel is specified** - `docs/OPEN_QUESTIONS.md` item 40:
  two labelled sections, one per procedure, each with its own Add button and
  counter. The layer already takes a `cfg.group` for all four coordinate
  functions, so the eight controls are buttons over calls that exist.
- **The naming pass is a task for this restructuring** rather than for the
  frontend alone, because the layer's forty function names are the vocabulary
  the menus and buttons will borrow. It should run over
  `docs/FUNCTION_INVENTORY.md` and the App's own elements together.
- **A Messages panel** mirroring what the toolbox prints is still wanted; the
  layer helps here, since every `ielec` function reports through its third
  output rather than printing.
- **The MRI/CT visualization window is new code**, not a port. It is the one
  piece of the frontend that has no 1.020 original to be faithful to.

---

## Not on the author's list, found on the way

Four of the forty-seven open questions want his decision rather than ours, and
three of the four are answered as of 19 October 2026 - items 40, 45, 46 and
47. What is left of them is in each item.

The repository is ready to move to GitHub: line endings are settled, the
example data was already published in 2017, and the vendored tree no longer
carries a broken macOS binary.

---

## What the new window got wrong, from using it (28-30 October 2026)

Emir's six, after driving `app/ui/iElectrodes2.m`. All six are done. The
record below is what each one turned out to be, which in two cases is not
what was guessed first, and in one case is not what was guessed second
either - the answer came from putting his screenshot of 1.020 next to one
of this window.

1. **The plots were too small and the panels too wide.** *Done.* The body
   splits 2.4 to 1 rather than 1.4 to 1, the foot strip is 120 and the
   contact table 200. The folding sizers wrote the old numbers back the
   first time a panel was folded; both are constants now, in one place.

2. **The 3-D brain looked bad**, and 4. **the contacts looked like they
   were floating.** *Done, and the cause was neither of the first two
   guesses.*

   The first guess was a coarse mesh. Measured, the file carries the full
   pial surface - 114 637 and 116 003 vertices - so the mesh was never it.

   The second guess was the half transparency 1.020 starts at, and the
   planning targets being drawn by default. Both were changed, and both
   were then put back: his screenshot of 1.020 shows a half-transparent
   brain *with* the planning targets, and that is the picture he called
   clear and high quality.

   What was actually missing is the lines between neighbouring contacts.
   1.020 draws them with `plotElectrodesLines`, which this repository
   already carries in `app/rendering/`; the old window calls it at
   `electrodes_gui.m:1982` and the new window never did. Without them an
   array is a scatter of identical dots and nothing says which dot belongs
   to which electrode. With them a grid reads as a lattice and a depth
   electrode as its own shaft. That one call is most of the difference
   between the two screenshots.

   Measured, for the record: the grid sits 1.4 mm outside the pial surface
   on average and the strip 2.3 mm, which is correct and is what the
   brain-shift projection exists for.

3. **It zoomed in on itself after any operation.** *Done.* `draw3D` framed
   the camera on every pass, so every checkbox, every added contact and
   every move of the cursor threw away a view that had been turned by
   hand. The camera is taken before the clear and put back after; framing
   happens when a project is opened and when the button in the view's own
   toolbar asks for it. A draw that had no surface to frame on no longer
   counts as a framing draw - it used to leave the limits measured without
   the surface, and clip the brain when it came back.

   The opening view is 1.020's fixed `view(-135, 25)` again. Aiming the
   camera at the middle of the contacts was tried instead and was worse in
   practice: it opened on the front of the head, where the brain is
   narrowest and fills least of the view.

5. **The brain could not be turned with the mouse.** *Done.* It could -
   `draw3D` sets the rotate and zoom interactions - but every view is built
   with its toolbar hidden, so nothing said so, and (3) undid any turn on
   the next redraw. The two views in space now carry a toolbar with rotate,
   pan and zoom; the three planes do not, because a plane that rotates
   under the pointer cannot be clicked accurately.

6. **Closing did not ask whether to save.** *Done.* Save is wired to
   `ielec.saveProject`, and closing asks when the project has changed.
   Whether it has is the length of `project.history`, leaving out
   `ielec.thresholdCT`: that one records a step every time a threshold
   moves, including once on the first visit to the Localize step, so
   counting it asked the user to save a project nobody had touched.

**The window and the right-hand column, 6 November 2026.** Four things
from using it, landed in f8d2be7 - which carries the previous commit's
message, "The contacts can be written out", because it was committed
before that message was replaced. The history was left alone; this is
where the reasons are.

- **It opened off the top of the screen.** The size was a number, 1560 by
  940 at [60 60], and the screen it was opened on is 1536 by 864 - what a
  1920 by 1080 panel at 125 per cent scaling comes to. So the window was
  24 points wider than the desktop and its top edge sat 136 points above
  the top of it, taking the title bar and the maximise and close buttons
  with it; the only way to resize it was to drag an edge. It is sized to
  the screen now, at most 94 per cent in each direction, and centred.
  Measured here afterwards: 1444 by 812 at [47 27].
- **The contacts sat at the head of the right column**, above the step's
  own controls, pushing the work of whatever step was showing down the
  column. They are at its foot now - the step is the work and the table
  is a reading of it. The folding sizer followed them; it was writing
  row 1, which is the step stack now.
- **The views take three quarters of the width**, where they took 2.4
  parts in 3.4.
- **The window comes back to the front after a file dialog.** `uigetfile`
  and `uiputfile` are native modal dialogs and the window they belong to
  does not necessarily come back with them: opening a project sent this
  one behind whatever else was open.

**The view switches, the commit after it.** The three view-block
sections are quieter than a step's own - a thinner bar, a lighter face, a
header that blends into the panel. They stay where the design notes put
them, applying to every step and so reachable from all of them, without
reading as part of the step. Which sections are quiet is decided by where
they are built rather than by name, so a section that moves changes with
it.

**Still open, found on the way.**

- **An anatomical label has nowhere to be seen.** The Anatomy step computes
  them and says how many it gave, but the contact table is label, x, y, z
  (`fillContactTable`) and the cursor panel is hard-coded to "(no
  anatomical label yet)". The old window shows the label of the contact
  under the cursor. Until that is wired, the labels are in the project and
  invisible.

- ~~The voxel view resets its camera the same way the 3-D view used to.~~
  *Done:* it keeps it, by the same capture-and-restore, with its own
  `FrameVoxelsNext`. A cloud turned to line a region up survives a
  threshold moving, which is the one thing brushing needs of it.
- `work.selection.contact` is left pointing at a contact of the array that
  was selected before. Nothing in the new window reads it yet, so there is
  no visible effect - but `work` is saved with the project, so the stored
  selection is inconsistent, and the old window pairs its two
  (`electrodes_gui.m:3499-3500`). Whoever wires contact selection meets
  this first.
- `choicesFor('model3d')` is dead: the row's control kind is `'model'`,
  which hardcodes its own list. Two lists for one control, agreeing today.
- 1.020 can switch the lattice off - `PlotConnCheckbox`, gating both
  `electrodes_gui.m:1963` and `:2104` - and the new window draws it
  unconditionally. A dense plan is a lot of lines: the example's 8x8
  planning grid alone is 112 of the 285. The drawing already falls back
  from spheres to dots past 600 contacts for the same reason, so the box
  this wants is the one 1.020 has.
- **The project does not record how big a contact is.** "Contacts drawn
  as" now offers *True size* beside Dots and Spheres, which draws a
  subdural contact 2.3 mm across the exposed face and a depth contact
  0.8 mm - but those are typical clinical values written into the window,
  not anything read from the patient's file. `checkElectrodeStructure.m`
  has no field for them. The file does say the kind, and the spacing
  agrees with it (10 mm for the example's grid and strip, 5 mm for its two
  depth electrodes, which is subdural and SEEG), so the guess is a good
  one - but a guess in the frontend is the wrong place for a number that
  belongs to the electrode. The right fix is a field on the array, written
  when it is built and carried in the .iel, which is a layer change and
  Alejandro's to approve.

  Still a marker, not a model: a contact is a sphere at true size, where a
  subdural contact is a disc lying on the surface and an SEEG contact a
  cylinder along its own shaft. The shaft is already drawn, as the lattice
  chain.

The 1.020 window asks none of these questions of itself, so there is
nothing to be faithful to here; this is the one piece of the frontend being
designed rather than ported - which is also why being faithful to it where
it *has* an answer, as in 2 and 4, turned out to be the right instinct.

**Index by hand, 6 November 2026.** The sixth of `ielec.reorderArray`'s
changes, and the last button in the Arrays step that looked live and did
nothing. The other five are a named turn or mirror, and between them they
reach eight of a *square* grid's orders - and only four of a rectangle's,
because `ielec.reorderArray` refuses a quarter turn unless the array is
square, which leaves the two mirrors and the reverse. The example's own `G`
is 4 by 5, so on that array the five buttons reach four of twenty
factorial. This one takes any permutation, so it is what is left for an
array that came out in an order no turn reaches.

(Name from a list is still `Enable 'off'` - disabled rather than dead, and
next in the queue.)

The interaction is the one `movelist` gave the 1.020 window - the contacts
in a list, one of them moved up or down - rebuilt as a modal `uifigure` so
it is themed and sized like the rest of this window rather than opening a
GUIDE figure inside it. It gives back the same permutation 1.020 handed the
layer, in the layer's own convention: the contact at position *i*
afterwards is the one that was at `order(i)`.

Two things it does that 1.020 did not. The list reads as positions - the
number is the place and the name beside it is who is in that place now -
which is the way round the reorder actually works, and it also makes every
line distinct for an array whose contacts have not been named yet. And an
order that was not changed is not sent: the layer accepts an identity
permutation quite happily, but it would go into `project.history` as a
reorder that reordered nothing.

Driven end to end to check the convention rather than argued: on the
example's `G`, two Move up presses on row 3 list `G3, G1, G2, G4`, the
window reports three of twenty contacts moved, and the contact table keeps
the names `G1 G2 G3 G4` while the x column goes from
`17.7 16.4 15.1 13.2` to `15.1 17.7 16.4 13.2`. The names stay with their
positions and the coordinates move, which is what makes this a repair for
an array numbered the wrong way round rather than a renaming. The
anatomical labels move with the contact, as they should - they belong to
the tissue, not to the channel number.

What that run checked was the coordinates, the names and the anatomical
labels. It did not check the voxel-to-contact map, and that one does not
follow: `docs/OPEN_QUESTIONS.md` item 54 is the inherited fault in
`reorderElectrodes`, which renumbers the clusters with the forward
permutation where the inverse is wanted. Every change that is not its own
inverse hits it, so a hand order hits it whenever it is not an involution
- measured on `G` with this order, the points per contact come out
`52 55 52 52` where the coordinates ask for `55 52 52 52`. Nothing on
screen is wrong, because nothing reads an accepted array's clusters, but
the `.iel` and the structure export persist a map that no longer matches
its contacts. This button does not introduce it and cannot avoid it; it
does make it ordinary rather than reachable only through a quarter turn on
a square array, which is one more reason to take that one line.

`themeTree` had no case for a listbox, so it gained one, beside the other
boxes one types or picks in.

**The menu bar becomes two tabs, 12 November 2026.** The author's design
notes were updated in the meeting of 12 November. Three things in them are
this change: Project is now a *panel* rather than a menu, Layout, Colours
and fonts, Options, About and Help are grouped under one `iElectrodes`
heading, and the toolbar is to be removed - which here it never was. The
*figure* has no toolbar: rotation and zoom come from the axes' own
interactions, and the 3-D and voxel axes carry a small `axtoolbar` of
their own with rotate, pan and zoom, which is the only place pan is
offered. So the thing the notes want gone does not exist, and what stands
in for it is already per-view, as the notes ask under "For each
Visualization".

So the strip now holds seven tabs: `Project`, the five steps, and
`iElectrodes` on its own at the far end, away from the six, because
nothing in it belongs to the work. With both of those in the strip the
figure has no `uimenu` left at all, and the row of pixels the menu bar was
taking goes to the views - which is what was asked for. The window's name
has left the strip as well: the title bar says it already, and the room
was wanted for the two new tabs. Measured: zero menu entries in the
figure, and all seven tabs build and wire both with a project open and
with none.

`STEPS` still means the five steps of the work. A second constant, `TABS`,
is what the strip is built from and what `setStep` accepts, so the tooltip
on a step can go on saying which number it is while Project and
iElectrodes say what they are instead.

**What the Project panel does.** All ten rows call the layer, where the
menu had eight of them disabled with a tooltip naming the function they
would call one day. New project is `ielec.newProject` - the one call that
needs no project open and the one that throws the open one away, so it
asks first if there is unsaved work, and it fetches its colour caches from
`ielec.colourCaches`, whose help says it exists for exactly that case. The
six load rows are one method: they differ only in what to ask for, what to
call, and whether the answer brings colours back, so a table of three
things is the whole difference between them.

Two of them are the same layer call with different arguments, as they are
in 1.020. Pial surfaces are kept whole, because an annotation carries one
label per vertex and a thinned surface would have vertices with no label -
the old window says so at `electrodes_gui.m:1092`. The envelope is thinned
to 15000, which is what the old window asks for at `:1253`, and nothing is
labelled on it. Centring is a ticked checkbox rather than a dialog after
every pair of file names; 1.020 asked each time and recommended Yes.

**The tick or cross** the notes ask for is beside each load row. Where the
two overlap they read the same project fields, so the panel and the bottom
bar cannot contradict each other - but they do not cover the same six. The
bottom bar marks the MRI, the CT, the atlas, the pial surfaces and the
envelope; the panel marks the CT, the mask, the atlas, the surfaces, the
envelope and the annotations. The mask and the annotations have no mark on
the bottom bar, and the MRI has none in the panel, since starting a project
is what loads it. Measured on the example, which carries all nine of the
fields involved: six crosses with no project open, six ticks with it open.

**What the notes ask for that is already true.** "Current info located at
the bottom bar" and the tick or cross for each file - `statusLine` has
printed the space and five of them for some time, which also answers "Status
bar - do we need it?": that is where this lives. Contacts, Messages and
Cursor are already collapsible. Build envelope is already under Anatomy,
where the notes now put it. "Name the contacts" was already its name here.

**Four things the review caught**, worth keeping written down because
three of them are the layer telling the frontend to do something and the
frontend not having done it.

- **A surface load has to say which space the project is in.**
  `ielec.loadSurfaces` leaves `currentSpace` alone on purpose - its help
  says "The button does that after its last question", so that an
  unreadable file cannot change the project's mind about its coordinates -
  and 1.020 writes it in both callbacks (`electrodes_gui.m:1175` for the
  surfaces, `:1293` for the envelope). This window only ever read the
  field. Without the write, `checkProjectStructure`'s default `'MNI'`
  stands, so New project followed by Load surfaces would put native
  coordinates under an MNI heading on the bottom bar and hand them to
  `ielec.label` as MNI.
- **A trim invalidates the parcellation's colours.** `ielec.trimImages`
  says so under its own THE COLOUR CACHES heading: `wmparcColors` is one
  colour per voxel, it is not in the project so it cannot be cropped
  there, and `report.trimmed` names the parcellation when it matters.
  Nothing raises if it is left - `image` simply paints one region's
  colours over another, at the wrong scale.
- **New surfaces invalidate the annotations' colours**, for the same reason
  one step along: those caches hold one row per *vertex*. That mismatch
  does not raise into the callback either; MATLAB refuses the
  `FaceVertexCData` and prints it to the command window, which is the one
  place this window cannot show anything. Both are now rebuilt through
  `ielec.colourCaches`, and if that fails the caches are cleared, because
  no colours is better than another thing's colours.
- **`report.trimmed` is not the test for whether anything was trimmed.** It
  names every volume indexed, whether or not the box was smaller than the
  volume, so with an MRI in the project it is never empty. What it was
  cropped to against what it was is the test.

One difference from 1.020 left deliberately: its parcellation button called
`labels2NativeSpace` straight after `ielec.loadAnatomy`
(`electrodes_gui.m:978`), so contacts were relabelled by the act of loading
an atlas. Here labelling stays the explicit step it is in the Anatomy tab,
so contacts keep the labels of the atlas they were labelled with until
Label the contacts is pressed. That is the honest order, but it is a
change, and Alejandro should know it.

**Still to do from the notes**, in the order they are worth doing:

- **Messages smaller and narrower.**
- **Where the space definition belongs.** The notes move "MNI - Native
  space definition" into the Project panel. This window shows it in
  Anatomy, disabled, because it is derived rather than chosen -
  `showAnatomySpace` explains why, and 1.020 derived it every time too. It
  is not in the Project panel for that reason, and whether it should appear
  there as a *reading* is Alejandro's to say.
- **Nothing loads the Harvard-Oxford atlas into `work`.** 1.020 loads it
  as it opens, in `app/config/defaultGuiVariables.m:15-19`, along with the
  MNI mesh and hull. This window never does. Not because it may not call
  that function - rule 8 is about the frontend reaching past the layer
  into the backend, and this window already calls `defaultColors` and
  `defaultDisplayOptions` from the same folder - but because what the
  function does is fill `work`, and `work` is the layer's, which is the
  thing the restructuring exists to stop the frontend doing.
  `ielec.startSession` does not load it either - its help says an atlas
  the caller already had "survives", which is 1.020 having loaded it
  first - and no `ielec` function does. So in a project whose space is MNI this window cannot
  label anything: measured on `examples/exampleMNIspace.iel`, which is in
  MNI space and carries none of `work.MNI_S_matrix`, `work.MNIlabels` or
  `work.MNIprob`, both `ielec.pointLabel` and `ielec.label` raise
  `ielec:noAtlas`. The Cursor box now says so instead of breaking the
  redraw, and Label the contacts reports it, but neither is the fix. The
  fix is a layer call that puts the three atlases in `work` - and whether
  it belongs on `ielec.startSession` as an option or in a function of its
  own is Alejandro's to say.
- **`anatomicLabelFS` reads off the end of the parcellation.** It indexes
  a cube of plus and minus the radius around the voxel
  (`src/labeling/anatomicLabelFS.m:91-92`) and never clamps it to the
  volume, so a point near a face raises `MATLAB:badsubscript`. Measured on
  `examples/exampleNativeSpace.iel`, a 175 by 256 by 256 volume at the
  default radius 2: voxels `[1 1 1]`, `[2 2 2]`, `[175 256 256]` and
  `[174 255 255]` all raise, `[3 3 3]` answers. So it is every voxel
  within 2 of a face - the corner of a 2-D view, and every cursor
  position on the first two slices of any plane. `goTo` clamps the cursor
  into the volume rather than refusing it, so these are ordinary clicks.
  1.020 has the same hole and no try, so there it threw out of `updateTAC`
  and took the crosshairs with it; the Cursor box now says "too near the
  edge of the volume" instead. The fix is in the backend - clamp the cube,
  or ask the single voxel at the edge - and it changes what
  `ielec.label` answers for a contact that close to a face too, so it is
  not a frontend decision.
- **The Anatomy tab's labelling settings never reach `work`.** The tab
  reads `work.options.atlasLabelingRadio` and `atlasLabelingMode` into its
  two controls and passes them in `cfg` to `ielec.label`; nothing writes
  them back, because the window never calls `ielec.setOptions`. So the
  Cursor box, which takes `ielec.pointLabel`'s defaults, labels with the
  configuration file's settings whatever the tab shows: choose "most
  probable", press Label, and the contact table fills with plain names
  while the box goes on showing `44% ...`. `ielec.pointLabel` accepts
  `cfg.mode` and `cfg.radius`, so the box can be asked the same question -
  but `ielec.setOptions` fills `work.options` from the defaults and
  records a step in the history, so calling it on every turn of a spinner
  is not the answer either. It wants deciding rather than patching, and it
  is the same question as the disabled Options row below.
- **The Cursor box is asked for a label while it is folded.**
  `redrawPlanes` calls `cursorLabel` with no test of
  `app.Sections.cursor.open`, so a folded box still costs a cube of the
  parcellation and a reload of `assets/FreeSurferColorLUT.mat` -
  `anatomicLabelFS` loads it on every call and caches nothing - per cursor
  move. Guarding it means the fold has to ask for the label back, which is
  a hook the section builder does not have yet.
- **Four rows of the iElectrodes tab do nothing** - Layout, Colours and
  fonts, Options, Help - and are disabled, exactly as they were as menu
  items. Options is the one with a layer function waiting
  (`ielec.setOptions`). About answers for itself.
- **"Processing history..." has no row anywhere.** The deleted Project menu
  listed it, disabled and with nothing behind it, and the new panel does
  not list it at all: nothing in this window shows `project.history`,
  though it reads its length for the saved mark. It belongs in the Project
  tab beside Info about this project, and it is the one row of the old menu
  that did not come across.

**Localize becomes a choice, 2 December 2026.** The design notes make this
step a switch - "Localize -> Switch (Clustering or Modeling)", then
"Clustering and Indexing (if clustering selected)" and "Fit a model (if
grid fit selected)" - where the window showed both sections at once. They
are two ways to the same array and they are not used together, and
`ielec.fitArray` says so from the other side: a fit does not touch the
contacts in progress and is held only to anchors, which is Alejandro's
answer in `docs/OPEN_QUESTIONS.md` item 40. So the step now builds the
chosen route and not the other one, and the threshold, which both routes
read, stays above the switch where both can see it.

What the two share is the kind and the size of the array. Both ask for
them - the notes list "Type and size options" under the indexing and
"Types" with "Electrode distance" under the fit - and the step is rebuilt
every time it is shown and every time the switch moves, so the controls
cannot be where that answer lives. `APP.ARRAYKIND` and `APP.LATTICE` hold
it, the way `APP.THR` already held the thresholds, and the boxes are a
view of them. That also fixes something that was wrong before the switch
existed: leaving Localize and coming back put the kind at Depth and the
size at one by one, whatever had been typed, and the next Index or Fit
would have used those instead.

The spacing is the fit's question only. A clustering has its contacts
already placed, so how far apart they should be is not asked, and the
indexing route shows two boxes rather than three. Which of the two are
read at all depends on the kind as well, and `showLatticeBoxes` now greys
the ones this route will not read rather than only the one the old
`showRowsBox` did: rows is a grid's question in both routes, and columns
is the fit's question for every kind - `ielec.fitArray` calls it contacts
per row - but not the indexing's, which sends it for a grid, counts it
itself for a strip, and does not send it at all for a depth.

Each route also gained the counter the notes ask for in both of them -
"Counter with the number of electrodes", "Counter with the number of
anchors (same function)" - and it is one function for the two, as the
notes say. They count `work.GS` and `work.anchors`, the two lists that are
not in an array yet.

`docs/OPEN_QUESTIONS.md` item 40 reads that pair of counters in the notes
as "one button, one variable and one counter, wearing two names", which is
what it was when both panels drew on `work.GS`. Alejandro's answer there
made the two lists genuinely separate and asked for "two buttons, one for
each procedure"; it says nothing about counters. So these are two counters
over two variables rather than one wearing two names - which follows from
his answer, but is this window's own reading of it, not something item 40
specifies.

**Then the review**, which caught one thing this change broke and one it
made silent.

Add anchor by hand is the only control in the window that fills
`work.anchors`, and it is on the modeling route. Delete, Clear and Undo
are the clustering route's, and before the switch both sections were on
screen together. Built apart, the modeling route could put an anchor down
and not pick it up - exactly the trap `removeHere` says in its own comment
it exists to close, since `work.anchors` reaches the `.iel` and an anchor
left in one silently holds the next fit to itself. Flipping back to the
other route is not a way out either: its Delete tries the contacts first
and only falls through to the anchors when nothing is within 2 mm, and
Clear never touches them at all - `ielec.clearCoordinates` defaults
`cfg.group` to the contacts. So the modeling route carries its own Delete
and Undo now. Delete there names the anchors and takes nothing else,
because the contacts in progress are not shown on that route and a Delete
that took one would take what the user cannot see. Undo is the same call
both times: `ielec.undoCoordinates` swaps the anchors along with the
contacts.

The silent one: `ielec.acceptArray` clears the contacts in progress, so
Fit consumes them, as the Index button's own pairing does and as the Fit
button has always done. The sentence above - that a fit does not touch the
contacts in progress - is true of `ielec.fitArray` and not of the button,
which accepts the array afterwards. With the two sections on screen
together the count said so; on the modeling route alone there is no count
of them, so the message says it instead, and Undo brings them back.

**The Cursor box says where the cursor is, 2 December 2026.** The design
notes ask for the current coordinates *and* the current anatomical label,
always visible. The coordinates were there; the second line was the
hard-coded `(no anatomical label yet)`. `ielec.pointLabel` answers it and
was written for exactly this - its own help says so, and says why it does
as little as it does: the cursor moves often, so it is one call for one
point. 1.020 asks it in the same place, at the end of its own redraw
(`electrodes_gui.m:1828-1839`), and this is those two lines with the cases
they leave out filled in.

Measured on `examples/exampleNativeSpace.iel`, whose session labels in
`prob` mode at radius 2: at contact 1 of array `G`, x 17.7 y -37.6
z 67.3, the box reads `97% ctx-rh-caudalmiddlefrontal`, and the same point
asked in `mode` reads `ctx-rh-caudalmiddlefrontal`. At the middle of the
volume it reads `unknown`, which is the backend's own word for a voxel
with no structure, not an empty box.

**What to write when nothing can answer is the frontend's question**,
which is why the layer reports `report.source` rather than deciding it -
its help says so, and so does `docs/API_LAYER.md` rule 2. Four cases, none
of them the user's fault. With no parcellation and a project not in MNI
space the source is `none` and the box keeps 1.020's own words, "No Native
Atlas loaded"; measured by emptying `project.wmparc`. In MNI space with no
template atlas in `work` the layer raises `ielec:noAtlas` and the box says
"No MNI atlas loaded" - see the entry above, and note that this is not
only a project that really is in MNI space: `checkProjectStructure`
defaults `currentSpace` to `'MNI'` for a file with no space and no
surfaces, `ielec.loadAnatomy` says in its help that loading a
parcellation does not touch the space, and `ielec.pointLabel` tests MNI
first - so a new project with a parcellation loaded and no surfaces reads
"No MNI atlas loaded" while the parcellation that could have answered is
never asked.

The third is a point too near the edge of the volume, which is the
backend's own hole and reads `(too near the edge of the volume)` - its own
entry below. The fourth is a point outside the atlas, which comes back as
the empty string; only `anatomicLabel` answers that, the MNI branch, so
this window cannot reach it yet and the guard is there for when it can.
In native space such a point reads `unknown`, which is
`anatomicLabelFS`'s own word and not an empty box.

The fifth is a real fault - a coordinate the layer refuses, a
parcellation it cannot read - and it is why this goes through a try. None
of the five may raise out of `cursorLabel`: it runs on every move of the
cursor and every change of slice, and `redrawPlanes` still has the
crosshairs, the contact table and the status line to draw after it, so an
unhandled `ielec:noAtlas` would have taken all three out on every project
that has not had surfaces loaded. None of them may write to the message
area either, which would fill with one line per pixel the cursor moves.
But the fifth keeps its identifier in the box - `(no label:
ielec:badOption)` - because a box that has no label and a box that could
not ask are not the same thing to whoever has to find out why. What the
try cannot quieten is `anatomicLabelFS`'s own `warning` calls, which have
no identifier and print to the command window once per cursor move when a
parcellation does not match its LUT; 1.020 called the same function in the
same place.

**A row of the answer is one line per region**, not a comma list. In
`prob` mode `anatomicLabelFS` writes one string per region above
`atlasLabelingMinProb`, which is 0.2 and so allows five, each already
carrying its share. Measured on the example: contact 4 of array `TR`
reports `44% Right-Hippocampus`, `25% ctx-rh-unknown` and
`25% ctx-rh-parahippocampal` - three regions and 71 characters, where the
box is 260 points wide with no word wrap, so a comma list would have shown
about forty characters and cut the rest off without a sign. 1.020 handed
the cell straight to a static text, which renders one line per entry, so
lines are also what it looked like there. The foot row is 120 points and
holds four lines with the coordinates above them; a point reporting five
regions loses the last, which is the row's height rather than the join.

The box's opening text says "No project open" now rather than naming a
label it has not got: `redrawPlanes` returns on an empty `app.Mixed`
without reaching the box, so until a project is open that line was
describing nothing.
