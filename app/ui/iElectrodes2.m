classdef iElectrodes2 < matlab.apps.AppBase
%IELECTRODES2  The iElectrodes 2 window.
%
%   iElectrodes2 opens it. iElectrodes2('clinicalDark') opens it dark.
%
%   Work in progress. The window draws a project and the views work; most
%   of the controls inside the five steps are not wired yet, and are
%   visibly inert rather than silently doing nothing.
%
%   THE SHAPE
%
%   Five steps across the top - Localize, Arrays, Anatomy, Planning, Export.
%   They are steps rather than pages: the views and the contact list stay put
%   and only the stack of controls under the contacts changes, so the picture
%   a person is working on never goes away when they move on.
%
%     top     the name, the five steps, the open file, light or dark
%     left    five views - three planes, the CT voxels, the surfaces -
%             with the cursor box and the messages under them
%     right   the contacts, the current step's controls, then the view
%             settings, which belong to no step
%     bottom  what the project has loaded, and what is in it
%
%   WHAT WORKS
%
%   Project > Open reads a .iel through ielec.openProject. The three planes
%   draw through ielview.sliceView, with the parcellation over them, the
%   contacts of every array, the planned targets and a crosshair; clicking
%   one moves the cursor. The CT threshold runs ielec.thresholdCT and plots
%   what it finds; one button brushes and then takes the brushed voxels
%   through ielec.selectVoxels. The 3-D view draws the surfaces, the
%   contacts, and the slices in space, and a click on the brain takes a
%   slice there.
%
%   The Localize step goes the whole way: threshold, brush, cluster
%   (ielec.cluster), add and remove contacts and anchors by hand, number
%   them (ielec.indexArray) or fit a model to them (ielec.fitArray), and
%   the array is put in the project (ielec.acceptArray). On the Arrays
%   step the arrays are listed, one can be picked, named
%   (ielec.nameContacts) and removed (ielec.deleteArray).
%
%   WHAT DOES NOT
%
%   On the Arrays step, "Name from a list", "Rotate / Flip" and "Index by
%   hand" are not wired. The Anatomy, Planning and Export steps are
%   placeholders throughout. A fit is not held to its anchors yet - that
%   needs the table saying which contact each anchor is.
%
%   "Radiological convention" is built and disabled on purpose: which way
%   round the planes are drawn is the one thing here that can be wrong
%   without looking wrong, and the old window has no such switch to copy.
%
%   WHY A CLASSDEF AND NOT A .mlapp
%
%   Same components as App Designer - uifigure, uigridlayout, uipanel - and
%   its base class. The difference is that this file is text, so it diffs and
%   reviews; a .mlapp is a zip that git stores as a blob. The old
%   electrodes_gui.fig already showed the cost of that.
%
%   Errors: iElectrodes2:badStep, iElectrodes2:noSection,
%   iElectrodes2:badTheme. The ielec: prefix belongs to the layer.
%
%   iElectrodes 2 - RITMO / FRONT Neurolab, University of Oslo
%
%   See also IELECTHEME.

    properties (Access = public)
        UIFigure    matlab.ui.Figure
        Theme       struct
        Step        char = 'Localize'
    end

    properties (SetAccess = private, GetAccess = public)
        % The two the layer passes about, held as the layer hands them back
        % and replaced only by a layer call. Readable from outside - a test
        % wants to see what was opened - but not writable, so the layer's
        % ownership of project state is structural here rather than a matter
        % of this window's own discipline (docs/OPEN_QUESTIONS.md item 48).
        Project     struct = struct()
        Work        struct = struct()
    end

    properties (Access = private)
        Controls    struct = struct()  % the controls a step wires up
        Scatter     = []        % the voxels on offer, as plotted
        Brushing    logical = false
        PickPoint   double = []     % where the brain was last clicked
        SphereCount double = 0      % how many spheres this drawing has made
        Thr         double = []     % the thresholds in the CT's own units
        DenoiseK    double = 1      % and the denoise kernel beside them
        % The Localize step is built fresh every time it is shown and
        % every time its own switch moves, so what the user chose there
        % is held here rather than in the controls: a kind that went back
        % to Depth, or a size that went back to one by one, would index
        % or fit the next array as something it is not.
        LocalizeMode char = 'Clustering'  % or 'Modeling'
        ArrayKind   char = 'Depth'      % Grid, Strip or Depth
        Lattice     double = [1 1 1]    % rows, columns, spacing in mm
        SurfaceAlpha double = 0.5  % the old AlphaSlider's own default
        FrameNext   logical = true  % the next 3-D draw places the camera
        FrameVoxelsNext logical = true  % and the next voxel draw
        SavedSteps  double = 0      % history length when last opened or saved
        MixValue    double = 0.5   % 0 the MRI alone, 1 the CT alone
        Mixed       = []        % the blended volume IELVIEW.MIXIMAGES makes
        Voxel       double = [] % where the cursor is, in voxels
        Caches      struct = struct()   % the colour caches the file carries
    end

    properties (Access = private)
        Root        matlab.ui.container.GridLayout
        TopBar      matlab.ui.container.GridLayout
        Body        matlab.ui.container.GridLayout
        LeftCol     matlab.ui.container.GridLayout
        ViewGrid    matlab.ui.container.GridLayout
        RightCol    matlab.ui.container.GridLayout
        StepStack   matlab.ui.container.GridLayout
        ViewBlock   matlab.ui.container.GridLayout
        InfoLabel   matlab.ui.control.Label
        StatusBar   matlab.ui.container.GridLayout

        StepButtons struct = struct()
        Views       struct = struct()
        Sections    struct = struct()
        Chips       matlab.ui.control.Label
        CountLabel  matlab.ui.control.Label
        FileLabel   matlab.ui.control.Label
        MessageBox  matlab.ui.control.TextArea
        ContactTable matlab.ui.control.Table
        ThemeSwitch matlab.ui.control.Switch

        % The small label beside each of the Project tab's load buttons,
        % saying whether the project has that file yet. Keyed by the row's
        % own name, as CONTROLS is. MAKECONTROL puts them here because
        % CONTROLS keeps only what a step wires up, and a mark is read
        % rather than pressed.
        Marks       struct = struct()
    end

    properties (Constant, Access = private)
        STEPS = {'Localize', 'Arrays', 'Anatomy', 'Planning', 'Export'}

        % What the strip holds, in order. The five steps are the work, and
        % the two at the ends are not: Project is the project and its
        % files, and iElectrodes is what the menu bar used to hold. The
        % design notes of 12 November make Project a panel and group
        % Layout, Colours and fonts, Options, About and Help under one
        % iElectrodes heading, and with both of them in the strip the
        % figure has no menu bar left - which is the row of pixels the
        % views get back.
        TABS = {'Project', 'Localize', 'Arrays', 'Anatomy', ...
                'Planning', 'Export', 'iElectrodes'}

        % The two panel heights the folding sizers also write. They were
        % numbers in three places, and changing the two in the building
        % code left the sizers putting the old ones back the first time a
        % panel was folded and unfolded.
        FOOTHEIGHT  = 120      % the strip under the views
        TABLEHEIGHT = 200      % the contact table
    end

    methods (Access = public)
        function app = iElectrodes2(themeName)
            if nargin < 1 || isempty(themeName), themeName = 'clinical'; end
            addToolboxPath();
            app.Theme = ielecTheme(themeName);

            app.buildWindow();
            app.buildTopBar();
            app.buildLeft();
            app.buildRight();
            app.buildStatusBar();
            app.showStep(app.Step);
            app.applyTheme();

            app.UIFigure.Visible = 'on';
            registerApp(app, app.UIFigure);
            app.UIFigure.CloseRequestFcn = @(~,~) app.closeRequested();
            if nargout == 0, clear app, end
        end

        function setStep(app, name)
            %SETSTEP  Show one of the strip's tabs.
            %
            %   The five steps of the work, Localize to Export, and the two
            %   that are not steps: Project and iElectrodes.
            if ~ismember(name, app.TABS)
                error('iElectrodes2:badStep', 'iElectrodes2: no tab called ''%s''.', name);
            end
            app.showStep(name);
        end

        function setTheme(app, which)
            %SETTHEME  'light' or 'dark', or the theme names 'clinical' and
            %   'clinicalDark' that the constructor takes.
            %
            %   Two vocabularies for two themes is one too many, but the
            %   switch on screen says light and dark and the constructor
            %   takes a theme name, so both arrive here. Translated rather
            %   than refused: setTheme('clinicalDark') used to throw a raw
            %   MATLAB error from inside the switch.
            switch which
                case {'light', 'clinical'},      which = 'light';
                case {'dark',  'clinicalDark'},  which = 'dark';
                otherwise
                    error('iElectrodes2:badTheme', ...
                        ['iElectrodes2: no theme called ''%s''. ' ...
                         'There are: light, dark.'], which);
            end
            app.ThemeSwitch.Value = which;
            app.switchTheme(which);
        end

        function openProject(app, file)
            %OPENPROJECT  Open a .iel and draw it.
            if nargin < 2 || isempty(file)
                [f, d] = uigetfile('*.iel', 'Open an iElectrodes project');
                app.toFront();
                if isequal(f, 0), return, end
                file = fullfile(d, f);
            end
            % the third output is the colour caches the file carries; they
            % are display data, which is why the layer hands them back
            % separately - and taking them saves recomputing a large
            % parcellation, which is seconds
            try
                [app.Project, app.Work, app.Caches] = ielec.openProject( ...
                    struct('file', file), [], []);
            catch err
                % The layer says why, with the identifier rule 5 promises.
                % Without this the window looks inert while a stack trace
                % lands in the command window, which is a poor way to find
                % out that a file is not a project.
                app.showMessage(['Could not open it: ' err.message]);
                return
            end

            [~, name, ext] = fileparts(file);
            app.settleProject([name ext], ['Opened ' name ext]);
        end

        function settleProject(app, fileLabel, said)
            %SETTLEPROJECT  Show a project that has just replaced the last.
            %
            %   What OPENPROJECT used to end with, now that NEWPROJECT
            %   needs the same. Everything here is about a project that is
            %   new to the window, so none of it can be left over from the
            %   one before.
            %
            %   FILELABEL goes in the strip; SAID starts the message, which
            %   finishes with the size of the volume.

            % nothing of the last project survives into this one
            app.PickPoint = [];
            app.Scatter   = [];
            app.Thr       = [];
            app.FrameNext = true;     % a new brain is framed afresh
            app.FrameVoxelsNext = true;

            app.Mixed = app.blendVolumes();
            D = size(app.Project.T1.img);
            app.Voxel = round(D / 2);

            app.FileLabel.Text = fileLabel;
            app.showMessage(sprintf('%s - %d x %d x %d', said, D));
            app.redrawPlanes();

            % The Arrays step keeps two things that REDRAWPLANES does not
            % touch: the list of arrays and the name box. Left alone, a
            % second project opened while that step is showing lists the
            % first project's arrays and holds the first project's name -
            % and Name would then rename this project's array after one
            % belonging to another. They are refreshed here rather than in
            % REDRAWPLANES because filling the table clears its selection,
            % and REDRAWPLANES runs on every move of the cursor.
            app.fillArrayTable();
            app.showSelectedName();
            app.showAnatomySpace();   % and which space this one is in

            app.resetThresholds();
            if ~isfield(app.Project, 'TAC') || isempty(app.Project.TAC)
                % no CT in this project: clear whatever the last one left,
                % rather than showing one patient's voxels under another's
                cla(app.Views.voxels.axes);
                app.Views.voxels.caption.Text = 'no CT loaded';
            end
            % Before the drawing, not after: a draw that throws would
            % otherwise leave the count describing the previous project.
            % Opening ends by thresholding the CT, which records a step -
            % STEPSWORTHSAVING is what leaves those out.
            app.SavedSteps = app.stepsWorthSaving();
            app.draw3D();
            app.markFiles();
            app.showCounts();

            % APP.ARRAYKIND, APP.LATTICE and APP.LOCALIZEMODE are left
            % alone on purpose, and they are the exception to the sentence
            % above. They describe the array the user is about to
            % localize, not the project: unlike APP.THR they are not in
            % any volume's units, so a grid of 8 by 8 at 3.5 mm means the
            % same thing in the next patient. 1.020 asked in a dialog
            % every time and so remembered nothing, which is the one thing
            % here that is deliberately not faithful to it.
        end

        function goTo(app, voxel)
            %GOTO  Put the cursor on a voxel and redraw.
            %
            %   goTo(app, [88 128 128]). Out of the volume is clamped to it
            %   rather than refused: a click near the edge means the edge.
            if isempty(app.Mixed), return, end
            D     = size(app.Project.T1.img);
            voxel = max(min(round(voxel(:)'), D), [1 1 1]);
            if isequal(voxel, app.Voxel), return, end
            app.Voxel = voxel;
            app.redrawPlanes();
            if app.checked('slicePlanes'), app.draw3D(); end
        end

        function resetThresholds(app)
            %RESETTHRESHOLDS  Start the thresholds where the old window did.
            %
            %   Its two sliders ran over the CT's range and sat at 0.5 and
            %   1 - read out of electrodes_gui.fig rather than assumed - so
            %   half way up the range to the top of it. Written here as the
            %   intensities they come to, because this window's fields are
            %   intensities. A CT with a different range gets different
            %   numbers, which is the point of computing them.
            if ~isfield(app.Project, 'TAC') || isempty(app.Project.TAC)
                return
            end

            % The layer already measured these when it loaded the CT; a
            % second pass over the volume to find them again is work for
            % nothing. (checkProjectStructure and ielec.loadCT both set them.)
            lo = double(app.Work.minValue);
            hi = double(app.Work.maxValue);
            app.Thr      = [round(lo + 0.5 * (hi - lo)), round(hi)];
            app.DenoiseK = 1;

            % Worked out whether or not the Localize step is showing: its
            % controls exist only while it is, and a project opened from
            % another step used to leave the panel saying "no CT loaded"
            % over a project that has one.
            if ~isfield(app.Controls, 'ctRange')
                return
            end
            r = app.Controls.ctRange;
            r(1).Value = app.Thr(1);
            r(2).Value = app.Thr(2);
            app.applyThreshold();
        end

        function fold(app, names)
            %FOLD  Collapse named panels: fold(app, {'contacts','messages'}).
            if ischar(names), names = {names}; end
            for k = 1:numel(names)
                if ~isfield(app.Sections, names{k})
                    error('iElectrodes2:noSection', ...
                        'iElectrodes2: no panel called ''%s''.', names{k});
                end
                if app.Sections.(names{k}).open
                    app.toggleSection(names{k});
                end
            end
        end

        function saveProject(app, file)
            %SAVEPROJECT  Write the project to a .iel file.
            if isempty(app.Mixed)
                app.showMessage('There is no project to save.');
                return
            end
            if nargin < 2 || isempty(file)
                % the folder it came from, not whatever the current one
                % happens to be - IELEC.OPENPROJECT records both
                suggestion = 'project.iel';
                if isfield(app.Work, 'FileName') && ~isempty(app.Work.FileName)
                    suggestion = app.Work.FileName;
                    if isfield(app.Work, 'PathName') && ~isempty(app.Work.PathName)
                        suggestion = fullfile(app.Work.PathName, suggestion);
                    end
                end
                [f, d] = uiputfile('*.iel', 'Save the project', suggestion);
                app.toFront();
                if isequal(f, 0), return, end
                file = fullfile(d, f);
            end
            try
                % the caches go with it, so that a large parcellation is
                % not computed again for a file that already holds it
                % isempty of a struct with no fields is false, so a
                % fieldless Caches would be passed as if it held the
                % colours and the writer would look for fields that are
                % not there. Hand it over only when there is something in
                % it; without it the layer computes them.
                if isempty(fieldnames(app.Caches))
                    [app.Project, app.Work] = ielec.saveProject( ...
                        struct('file', file), app.Project, app.Work);
                else
                    [app.Project, app.Work] = ielec.saveProject( ...
                        struct('file', file), app.Project, app.Work, app.Caches);
                end
            catch err
                app.showMessage(['Could not save it: ' err.message]);
                return
            end
            app.SavedSteps = app.stepsWorthSaving();
            [~, name, ext] = fileparts(file);
            app.FileLabel.Text = [name ext];
            app.showMessage(sprintf('Saved %s', [name ext]));
        end

        function yes = unsaved(app)
            %UNSAVED  Has anything been done since the project was opened?
            %
            %   Every layer call that produces something records a step, so
            %   the length of the history is what has happened to this
            %   project. Nine of the layer's functions record nothing, but
            %   those are the ones that only report - they change nothing
            %   there would be anything to save.
            yes = ~isempty(app.Mixed) && ...
                app.stepsWorthSaving() ~= app.SavedSteps;
        end

        function n = stepsWorthSaving(app)
            %STEPSWORTHSAVING  History steps that are not just the view.
            %
            %   IELEC.THRESHOLDCT records a step like every other call that
            %   produces something, and this window calls it whenever a
            %   threshold moves - including once on the first visit to the
            %   Localize step, before the user has done anything. Counted,
            %   a window would ask to save a project nobody had touched.
            %   What it produces lives in work, not in the project, so
            %   leaving it out costs the file nothing.
            n = 0;
            for s = fieldOrEmpty(app.Project, 'history')
                step = s{1};
                if isstruct(step) && isfield(step, 'function') && ...
                        strcmp(step.function, 'ielec.thresholdCT')
                    continue
                end
                n = n + 1;
            end
        end

        function closeRequested(app)
            %CLOSEREQUESTED  Ask before throwing work away.
            if ~app.unsaved()
                delete(app);
                return
            end
            answer = uiconfirm(app.UIFigure, ...
                'This project has changes that have not been saved.', ...
                'Close iElectrodes 2', ...
                'Options', {'Save and close', 'Close without saving', 'Cancel'}, ...
                'DefaultOption', 1, 'CancelOption', 3, 'Icon', 'warning');
            switch answer
                case 'Save and close'
                    app.saveProject();
                    % a save that was cancelled, or failed, leaves the
                    % changes where they are - so do not close over them
                    if app.unsaved(), return, end
                    delete(app);
                case 'Close without saving'
                    delete(app);
            end
        end

        function delete(app)
            delete(app.UIFigure);
        end
    end

    % ==================================================================
    methods (Access = private)

        function buildWindow(app)
            app.UIFigure = uifigure('Visible', 'off');
            app.UIFigure.Name = 'iElectrodes 2';

            % Sized to the screen rather than to a number. 1560 by 940 at
            % [60 60] was taller than a 1536 by 864 desktop - which is
            % what a 1920 by 1080 screen at 125 per cent scaling comes to
            % - so the top of the window sat 136 points above the top of
            % the screen and its title bar, with the maximise and close
            % buttons on it, could not be reached. Measured there; it
            % would have been off any laptop screen.
            screen = get(groot, 'ScreenSize');
            wh     = min([1560 940], round(screen(3:4) * 0.94));
            app.UIFigure.Position = [ ...
                screen(1) + round((screen(3) - wh(1)) / 2), ...
                screen(2) + round((screen(4) - wh(2)) / 2), wh];

            app.Root = uigridlayout(app.UIFigure, [3 1]);
            app.Root.RowHeight   = {44, '1x', 26};
            app.Root.ColumnWidth = {'1x'};
            app.Root.Padding     = [10 8 10 8];
            app.Root.RowSpacing  = 8;

            app.Body = uigridlayout(app.Root, [1 2]);
            app.Body.Layout.Row    = 2;
            % the views take what the panels do not need: they are the
            % work, and the boxes beside them are what is said about it
            app.Body.ColumnWidth   = {'3x', '1x'};
            app.Body.RowHeight     = {'1x'};
            app.Body.Padding       = [0 0 0 0];
            app.Body.ColumnSpacing = 10;
        end

        function mixed = blendVolumes(app)
            % The colours are the toolbox's own - app/config/defaultColors.m
            % - so the new window and the old one tint an image the same.
            %
            % MIXIMAGES normalises each volume to 0..1 itself and only
            % then applies opt.win, as an offset and a scale:
            % (img - win(1)) / win(2). The window is therefore in normalised
            % units, not in intensities - give it the volume's own range and
            % the image comes out black. The old window takes it from two
            % sliders that run 0 to 1 and start at 0 and 1, read out of
            % electrodes_gui.fig rather than assumed, which is [0 1]: the
            % whole range, nothing clipped. The MRI and CT window controls
            % the design notes ask for are what will move it.
            %
            % mixValue 0 is the MRI on its own. The two colours overlap, so
            % MIXIMAGES mixes linearly and 0 weighs the CT out.
            c = defaultColors();
            opt.colorT1         = c.colorT1;
            opt.colorCT         = c.colorCT;
            opt.edgeCTchannels  = c.edgeCTchannels;
            opt.percentileThres = c.percentileThres;
            opt.edgeCT          = app.checked('ctEdge');

            opt.win = [0 1];

            T1 = single(app.Project.T1.img);

            CT = [];
            if isfield(app.Project, 'TAC') && ~isempty(app.Project.TAC)
                CT = single(app.Project.TAC.img);
            end
            % 0 is the MRI alone and 1 the CT alone; in between, because
            % the two colours overlap, MIXIMAGES weighs them linearly
            mixed = ielview.mixImages(T1, CT, app.MixValue, opt);
        end

        function redrawPlanes(app)
            if isempty(app.Mixed), return, end
            voxdim = abs(diag(app.Project.S2(:,1:3))');
            for pl = 1:3
                v  = app.Voxel(pl);
                ax = app.Views.(app.planeName(pl)).axes;
                [img, lims, aspect] = ielview.sliceView(app.Mixed, pl, v, voxdim);
                cla(ax);
                im = image(ax, img);
                im.ButtonDownFcn = @(~,~) app.planeClicked(pl);
                hold(ax, 'on');
                app.drawAtlas(ax, pl, v, voxdim);
                app.drawContacts2D(ax, pl, v);
                if app.checked('crosshair')
                    app.drawCross(ax, pl, lims);
                end
                hold(ax, 'off');
                % after the drawing, because IMAGE resets them
                ax.XLim = lims(1,:);
                ax.YLim = lims(2,:);
                ax.DataAspectRatio = aspect;
                ax.YDir = 'normal';
                ax.XDir = 'reverse';
                ax.XTick = []; ax.YTick = [];
                app.Views.(app.planeName(pl)).caption.Text = ...
                    sprintf('%d of %d', v, size(app.Mixed, pl));
            end

            % A cell of lines rather than one string with newlines in it:
            % a UILABEL renders one entry per line, which is what the
            % design notes' two lines are and what 1.020 handed its own
            % static text (electrodes_gui.m:1839).
            crd = mesh2AnatSpace(app.Voxel, app.Project.S2);
            app.InfoLabel.Text = [ ...
                {sprintf('x %.1f    y %.1f    z %.1f', crd)}; ...
                app.cursorLabel(crd)];

            app.CountLabel.Text = app.countLine();
            app.fillContactTable();
            app.Chips.Text = app.statusLine();
        end

        function drawContacts2D(app, ax, pl, v)
            % The contacts this slice passes through, and the planned ones.
            %
            % The coordinates go on the axes as plain voxel numbers on the
            % two in-plane dimensions, which land where they belong because
            % the slice was turned and the x axis reversed - the same pair
            % of facts, kept together. Within one voxel of the slice is the
            % old views' rule, not a new one.
            %
            % Red grid, blue depth, green planned: the toolbox's own
            % colours, so a reader coming from version 1 reads the same
            % image. app/config/defaultColors.m.
            c       = defaultColors();
            inPlane = setdiff(1:3, pl);

            arrays = fieldOrEmpty(app.Project, 'electrodes');
            for k = 1:numel(arrays)
                if strcmp(arrays{k}.Type, 'grid')
                    col = c.electrodesGrid2D;
                else
                    col = c.electrodesDepth2D;
                end
                app.plotArray2D(ax, arrays{k}, pl, v, inPlane, ...
                    col, c.electrodesMarker2D);
            end

            % The same box that governs them in space. It said "Planned
            % targets" and governed only the 3-D view, so a project with a
            % plan filled the planes with green crosses that nothing could
            % turn off. 1.020 has a box for this overlay too, ticked.
            if app.checked('planned')
                targets = fieldOrEmpty(app.Project, 'targets');
                for k = 1:numel(targets)
                    % the guard PLOTARRAY2D applied before this loop
                    % stopped going through it, and the one the view in
                    % space still applies
                    if ~isfield(targets{k}, 'x') || isempty(targets{k}.x)
                        continue
                    end
                    [tx, ty, tz] = app.targetCoords(targets{k});
                    app.plotPoints2D(ax, [tx(:) ty(:) tz(:)], pl, v, ...
                        inPlane, c.target2D, c.targetMarker2D);
                end
            end

            % The contacts being built, which are not an array yet, and the
            % anchors beside them. The old window shows these only in the
            % 3-D threshold view; on the planes is where you can see whether
            % a contact landed on the metal, so they are here too, in the
            % theme's own colours so they are not taken for an accepted
            % array.
            t = app.Theme;
            app.plotPoints2D(ax, fieldOrNumeric(app.Work, 'GS'), ...
                pl, v, inPlane, t.dot, 'o');
            app.plotPoints2D(ax, fieldOrNumeric(app.Work, 'anchors'), ...
                pl, v, inPlane, t.dotSel, 's');
        end

        function drawAtlas(app, ax, pl, v, voxdim)
            % The parcellation over the slice, at the toolbox's own
            % transparency. The colours are the cache the file carried, so
            % this costs a slice, not a parcellation.
            if ~app.checked('showAtlas'), return, end
            if ~isfield(app.Caches, 'wmparcColors') || ...
                    isempty(app.Caches.wmparcColors)
                return
            end
            img  = ielview.sliceView(app.Caches.wmparcColors, pl, v, voxdim);
            mask = double(sum(img, 3) > 0) * defaultColors().alphaAtlas;
            image(ax, img, 'AlphaData', mask, 'PickableParts', 'none');
        end

        function drawCross(app, ax, pl, lims)
            %DRAWCROSS  Four segments with a gap where the cursor is.
            %
            %   The gap is the point: a crosshair drawn through the voxel it
            %   marks hides the thing being looked at.
            %
            %   A line that runs along an axis takes that axis's colour -
            %   red x, green y, blue z - so a view says which two axes it is
            %   showing without being labelled. Written once here; the old
            %   window wrote it out three times, once per plane.
            c       = defaultColors();
            names   = {'x', 'y', 'z'};
            inPlane = setdiff(1:3, pl);
            a  = inPlane(1);   b  = inPlane(2);
            pa = app.Voxel(a); pb = app.Voxel(b);

            line(ax, [lims(1,1) pa-1], [pb pb], 'Color', c.(names{a}), ...
                'PickableParts', 'none');
            line(ax, [pa+1 lims(1,2)], [pb pb], 'Color', c.(names{a}), ...
                'PickableParts', 'none');
            line(ax, [pa pa], [lims(2,1) pb-1], 'Color', c.(names{b}), ...
                'PickableParts', 'none');
            line(ax, [pa pa], [pb+1 lims(2,2)], 'Color', c.(names{b}), ...
                'PickableParts', 'none');
        end

        function plotPoints2D(app, ax, pts, pl, v, inPlane, col, marker)
            %PLOTPOINTS2D  Points on one plane, near it or all of them.
            %
            %   PTS is N-by-3 in anatomical millimetres. Which of them are
            %   drawn is the "All contacts, not just this slice" box: off,
            %   only those within a voxel of the slice; on, every one of
            %   them flattened onto it, which is what the old window's
            %   Collapse does.
            if isempty(pts), return, end
            m = AnatSpace2Mesh(pts, app.Project.S2);

            if app.checked('collapse')
                near = true(size(m,1), 1);
            else
                near = abs(m(:,pl) - v) < 1;
            end
            if ~any(near), return, end

            % PickableParts none so that clicking a contact moves the
            % cursor there rather than being swallowed by the marker
            line(ax, m(near, inPlane(1)), m(near, inPlane(2)), ...
                'Marker', marker, 'Color', col, 'LineStyle', 'none', ...
                'MarkerSize', 7, 'LineWidth', 1.2, 'PickableParts', 'none');
        end

        function plotArray2D(app, ax, array, pl, v, inPlane, col, marker)
            if ~isfield(array, 'x') || isempty(array.x), return, end
            [px, py, pz] = app.contactCoords(array);
            app.plotPoints2D(ax, [px(:) py(:) pz(:)], pl, v, inPlane, ...
                col, marker);
        end

        function showCoordinateChoice(app)
            %SHOWCOORDINATECHOICE  Grey the choice the format does not read.
            %
            %   IELEC.EXPORT says so itself: 'structure' and 'targetLabels'
            %   "write what they write and ignore it". A choice that is
            %   read for five formats and ignored for two should not look
            %   the same in all seven.
            if ~isfield(app.Controls, 'exportCoordinates'), return, end
            reads = ~ismember(app.Controls.exportFormat.Value, ...
                              {'structure', 'targetLabels'});
            coords = app.Controls.exportCoordinates;
            for i = 1:numel(coords)
                if isvalid(coords(i))
                    coords(i).Enable = matlab.lang.OnOffSwitchState(reads);
                end
            end
        end

        function exportPressed(app)
            %EXPORTPRESSED  Write the contacts out in the chosen format.
            if ~app.hasProject(), return, end

            format = app.Controls.exportFormat.Value;
            if strcmp(format, 'targetLabels')
                % Refused outright, because it cannot work on any project
                % this toolbox writes. ALABELSTARGETS2TXT_NEW indexes the
                % targets as a struct array, and past that reads .n,
                % .alpha, .name and a .coordinates that
                % CHECKELECTRODESTRUCTURE empties - and the fields it
                % wants beyond those exist only for a planning array of
                % Type 'depth'. A cell raises on the first dot; a struct
                % array gets as far as opening the file and then raises
                % on the second field, leaving an orphan behind. The old
                % window fails the same way and
                % tests/test_ielecExport.m pins it.
                %
                % Refusing before the layer is a departure from the rule
                % that the layer says what it will not do. It is made
                % here because the layer's answer is a subscript error
                % and because the failure is total rather than a matter
                % of this project's contents.
                app.showMessage(['targetLabels cannot be written: its ' ...
                    'writer expects a target structure the toolbox no ' ...
                    'longer uses. docs/OPEN_QUESTIONS.md item 28.']);
                return
            end

            file = app.askWhereToWrite(format);
            if isempty(file), return, end

            cfg = struct('file', file, 'format', format, ...
                         'coordinates', app.chosenIn('exportCoordinates', ...
                                                     'contacts'));
            try
                [app.Project, app.Work, report] = ielec.export( ...
                    cfg, app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end
            app.showMessage(app.wroteWhat(report));

            % BIDS is two files: the coordinates and the json beside them
            % saying what they mean. The old window asks for both names in
            % a row rather than deriving the second (electrodes_gui.m:833).
            if strcmp(format, 'bids')
                app.showMessage(['BIDS needs the coordinate system file ' ...
                    'beside it - choose where it goes, or cancel.']);
                drawnow;   % or the line is not up before the dialog blocks

                % offered beside the file it belongs to, which is where
                % the old window offers it: it records the folder the
                % first dialog chose (electrodes_gui.m:775) and opens the
                % second one there
                json = app.askWhereToWrite('bidsCoordinateSystem', ...
                    fileparts(report.file));
                if isempty(json), return, end
                cfg.file   = json;
                cfg.format = 'bidsCoordinateSystem';
                try
                    [app.Project, app.Work, report] = ielec.export( ...
                        cfg, app.Project, app.Work);
                catch err
                    app.showMessage(err.message);
                    return
                end
                app.showMessage(['and ' app.wroteWhat(report)]);
            end
        end

        function said = wroteWhat(~, report)
            %WROTEWHAT  What was written, where, and in what.
            %
            %   The folder as well as the name: the dialog starts in the
            %   project's folder and the user is free to go elsewhere, so
            %   a window that says only the name never says where it went.
            %
            %   And the coordinates only for the formats that read them.
            %   IELEC.EXPORT reports back whatever it was given, so naming
            %   it for 'structure' - which ignores it - would be a true
            %   field in a false sentence: that file is the same whichever
            %   way the segment is set.
            [folder, name, ext] = fileparts(report.file);
            said = sprintf('%d contacts written to %s%s in %s - %s', ...
                report.contacts, name, ext, folder, report.format);
            if ~ismember(report.format, {'structure', 'targetLabels'})
                said = sprintf('%s, %s', said, report.coordinates);
            end
            said = [said '.'];
        end

        function file = askWhereToWrite(app, format, startIn)
            %ASKWHERETOWRITE  The save dialog, with the format's own suffix.
            %
            %   The suffixes are IELEC.EXPORT's own, listed in its help.
            switch format
                case {'structure', 'fieldtrip'},  suffix = '*.mat';
                case 'bids',                      suffix = '*.tsv';
                case 'bidsCoordinateSystem',      suffix = '*.json';
                otherwise,                        suffix = '*.txt';
            end
            % A folder, not a folder with a wildcard on the end. MATLAB
            % accepts the wildcard as the third argument - it is kept for
            % backward compatibility - but it uses it as the *file name*,
            % so the name box opens holding the literal text "*.mat".
            % The old window passes the bare folder
            % (electrodes_gui.m:733), and so does SAVEPROJECT.
            if nargin < 3 || isempty(startIn)
                startIn = '';
                if isfield(app.Work, 'PathName') && ...
                        ~isempty(app.Work.PathName)
                    startIn = app.Work.PathName;
                end
            end
            [f, d] = uiputfile(suffix, ['Write the ' format ' file'], startIn);
            app.toFront();
            if isequal(f, 0)
                file = '';
                return
            end
            file = fullfile(d, f);
        end

        function labelPressed(app)
            %LABELPRESSED  Give every contact its anatomical label.
            if ~app.hasProject(), return, end

            % 'most probable' and 'probabilistic' are what the panel says;
            % 'mode' and 'prob' are what the layer takes. The mapping is
            % here because CHOICESFOR says it belongs to whoever wires it.
            if strcmp(app.Controls.inclusionMode.Value, 'most probable')
                mode = 'mode';
            else
                mode = 'prob';
            end

            % The space is the project's, and the two settings belong
            % to the parcellation alone. IELEC.LABEL refuses radius and
            % mode in MNI rather than ignoring them - the MNI atlas is
            % probabilistic and has neither - so sending them there would
            % make MNI labelling impossible from this window. The old
            % window sent the space and nothing else
            % (electrodes_gui.m:1028).
            cfg = struct('space', fieldOrText(app.Project, 'currentSpace'));
            if ~strcmp(cfg.space, 'MNI')
                cfg.radius = app.Controls.labelRadius.Value;
                cfg.mode   = mode;
            end
            try
                [app.Project, app.Work] = ielec.label( ...
                    cfg, app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end

            % What it did, counted rather than claimed. Every contact
            % comes back with something: one outside the anatomy is
            % 'unknown', and with no parcellation loaded every one of them
            % is 'no atlas loaded' - LABELELECTRODESNATIVE fills that in
            % and returns successfully. Counting non-empty answers would
            % therefore report 44 of 44 for a project with no atlas at
            % all, which is the opposite of what happened.
            %
            % The column-major read is deliberate: in 'prob' mode aLabels
            % is N-by-M, and the first N linear indices are its first
            % column - the most probable label of each contact.
            arrays  = fieldOrEmpty(app.Project, 'electrodes');
            nothing = {'unknown', 'no atlas loaded'};
            named = 0; total = 0; example = '';
            for k = 1:numel(arrays)
                a = arrays{k};
                n = numel(fieldOrEmpty(a, 'x'));
                total = total + n;
                if ~isfield(a, 'aLabels'), continue, end
                for c = 1:min(n, numel(a.aLabels))
                    this = char(string(a.aLabels{c}));
                    if isempty(this), continue, end
                    % 'prob' mode writes "97% ctx-rh-..." - the share is
                    % the answer, not part of the region's name
                    bare = strtrim(regexprep(this, '^\s*\d+%\s*', ''));
                    if any(strcmpi(bare, nothing)), continue, end
                    named = named + 1;
                    if isempty(example), example = this; end
                end
            end

            said = sprintf('%d of %d contacts given a region, %s space', ...
                named, total, cfg.space);
            if isfield(cfg, 'radius')
                said = sprintf('%s, %g voxels around each', said, cfg.radius);
            end
            said = [said '.'];
            if ~isempty(example)
                said = sprintf('%s First: %s', said, example);
            elseif total > 0
                said = [said ' None of them - is an atlas loaded?'];
            end
            app.showMessage(said);
        end

        function markFiles(app)
            %MARKFILES  A tick or a cross beside each load button.
            %
            %   Only the Project tab builds those rows, so most of the time
            %   there is nothing to write: MARKS still holds what the last
            %   Project tab made, and those controls have been deleted.
            %   Checked with ISVALID rather than by which tab is up,
            %   because a tab is shown by rebuilding it and the two would
            %   disagree for the moment in between.
            %
            %   The fields are the ones STATUSLINE reads, so the marks and
            %   the bottom bar cannot say different things.
            yes  = char(10003);
            no   = char(10007);
            rows = { 'fileCT',       {'TAC'}
                     'fileMask',     {'mask'}
                     'fileAtlas',    {'wmparc'}
                     'filePial',     {'verticesR', 'verticesL'}
                     'fileEnvelope', {'vertices_SCE_R', 'vertices_SCE_L'}
                     'fileAnnot',    {'AnnotLabel_R', 'AnnotLabel_L'} };
            for k = 1:size(rows, 1)
                name = rows{k,1};
                if ~isfield(app.Marks, name) || ~isvalid(app.Marks.(name))
                    continue
                end
                there  = false;
                fields = rows{k,2};
                for i = 1:numel(fields)
                    there = there || has(app.Project, fields{i});
                end
                if there
                    app.Marks.(name).Text    = yes;
                    app.Marks.(name).Tooltip = 'the project has this';
                else
                    app.Marks.(name).Text    = no;
                    app.Marks.(name).Tooltip = 'not in the project yet';
                end
            end
        end

        function newProjectPressed(app)
            %NEWPROJECTPRESSED  Start a project from an MRI.
            %
            %   The one call here that does not need a project open, and
            %   the one that throws the open one away - IELEC.NEWPROJECT
            %   takes the MRI and builds an empty project around it. Asked
            %   about first for that reason.
            if app.unsaved()
                % Three ways out, as CLOSEREQUESTED offers and as the old
                % window's own New did (electrodes_gui.m:387): a user with
                % work to keep should not have to cancel and go looking
                % for Save.
                answer = uiconfirm(app.UIFigure, ...
                    ['This project has changes that have not been saved. ' ...
                     'Starting a new one leaves them behind.'], ...
                    'New project', ...
                    'Options', {'Save first', 'Start without saving', 'Cancel'}, ...
                    'DefaultOption', 1, 'CancelOption', 3, 'Icon', 'warning');
                switch answer
                    case 'Save first'
                        app.saveProject();
                        % a save that was cancelled or failed leaves the
                        % work where it was, and starting over would lose
                        % the thing the user just asked to keep
                        if app.unsaved()
                            app.showMessage('Not saved, so nothing was started.');
                            return
                        end
                    case 'Start without saving'
                        % on their head
                    otherwise
                        return
                end
            end

            [f, d] = uigetfile(app.volumeFilter(), ...
                'The MRI for the new project');
            app.toFront();
            if isequal(f, 0), return, end

            try
                % WORK rather than [], as the old window passes it
                % (electrodes_gui.m:421): IELEC.NEWPROJECT's help promises
                % the processing options and the shared MNI resources
                % survive, and cfg.voxdim comes from work.options.
                [app.Project, app.Work] = ielec.newProject( ...
                    struct('mri', fullfile(d, f)), [], app.Work);
            catch err
                app.showMessage(['Could not start it: ' err.message]);
                return
            end

            % A project this new has no colours yet and no file to have
            % carried any, and IELEC.COLOURCACHES is there for this case as
            % well as for a project that moved - its help says so. After
            % the try above, not inside it: the project is made by now, and
            % a colour that could not be worked out should not be reported
            % as a project that could not be started.
            app.rebuildCaches();

            % no .iel yet, and the strip should not imply there is one
            app.settleProject(['(unsaved) ' f], ['New project from ' f]);

            % SETTLEPROJECT takes the history as the saved mark, which is
            % right for a file that was just read and wrong for a project
            % that has never been written: IELEC.NEWPROJECT records a step,
            % so the mark would make a brand-new project count as saved and
            % the window would throw it away without asking. Nothing has
            % been saved, so the mark is nothing.
            app.SavedSteps = 0;
        end

        function loadFilePressed(app, what)
            %LOADFILEPRESSED  Put a file into the open project.
            %
            %   The six load rows of the Project tab. Each is a layer call
            %   that takes file names and nothing else, so they differ only
            %   in what to ask for, what to call, and whether the answer
            %   brings colours with it.
            if ~app.hasProject(), return, end

            surfaces = {'*.pial;*.white;*.surf', ...
                            'FreeSurfer surfaces (*.pial, *.white)'
                        '*.*', 'All files'};
            smoothed = {'*.pial-outer-smoothed', ...
                            'Smoothed cortical envelope'
                        '*.*', 'All files'};
            labelled = {'*.annot', 'FreeSurfer annotations (*.annot)'
                        '*.*', 'All files'};

            switch what
                case 'ct'
                    asks = {'The CT volume'};
                    filter = app.volumeFilter();  said = 'CT';
                case 'mask'
                    asks = {'The brain mask'};
                    filter = app.volumeFilter();  said = 'Brain mask';
                case 'atlas'
                    asks = {'The parcellation (aparc+aseg, wmparc)'};
                    filter = app.volumeFilter();  said = 'Atlas';
                case 'pial'
                    asks = {'The RIGHT pial surface', 'The LEFT pial surface'};
                    filter = surfaces;            said = 'Pial surfaces';
                case 'envelope'
                    asks = {'The RIGHT smooth cortical envelope', ...
                            'The LEFT smooth cortical envelope'};
                    filter = smoothed;            said = 'Envelope';
                case 'annotations'
                    asks = {'The RIGHT annotation', 'The LEFT annotation'};
                    filter = labelled;            said = 'Annotations';
                otherwise
                    error('iElectrodes2:badFile', ...
                        'iElectrodes2: nothing to load called ''%s''.', what);
            end

            files = cell(1, numel(asks));
            for k = 1:numel(asks)
                [f, d] = uigetfile(filter, asks{k});
                app.toFront();
                if isequal(f, 0)
                    app.showMessage('Nothing loaded.');
                    return
                end
                files{k} = fullfile(d, f);
            end

            centre = app.centreWanted();
            try
                switch what
                    case 'ct'
                        [app.Project, app.Work] = ielec.loadCT( ...
                            struct('ct', files{1}), app.Project, app.Work);
                    case 'mask'
                        [app.Project, app.Work] = ielec.loadMask( ...
                            struct('mask', files{1}), app.Project, app.Work);
                    case 'atlas'
                        [app.Project, app.Work, app.Caches.wmparcColors] = ...
                            ielec.loadAnatomy(struct('file', files{1}), ...
                                              app.Project, app.Work);
                    case 'pial'
                        % Kept whole, as the old window keeps them
                        % (electrodes_gui.m:1092): an annotation has one
                        % label per vertex, so a thinned surface would
                        % have vertices with no label.
                        [app.Project, app.Work] = ielec.loadSurfaces( ...
                            struct('right', files{1}, 'left', files{2}, ...
                                   'target', 'pial', 'centre', centre), ...
                            app.Project, app.Work);
                    case 'envelope'
                        % and the envelope thinned to the same 15000 the
                        % old window asks for (electrodes_gui.m:1253) -
                        % nothing is labelled on it, and it is what the
                        % arrays are projected onto
                        [app.Project, app.Work] = ielec.loadSurfaces( ...
                            struct('right', files{1}, 'left', files{2}, ...
                                   'target', 'envelope', 'centre', centre, ...
                                   'resample', 15000), ...
                            app.Project, app.Work);
                    case 'annotations'
                        [app.Project, app.Work, colours] = ...
                            ielec.loadAnnotations(struct( ...
                                'right', files{1}, 'left', files{2}), ...
                                app.Project, app.Work);
                        app.Caches.AnnotColor_R = colours.right;
                        app.Caches.AnnotColor_L = colours.left;
                end
            catch err
                app.showMessage(['Could not load it: ' err.message]);
                return
            end

            % The patient's own surfaces are in the patient's own space,
            % and reading them is what settles the question. IELEC.LOADSURFACES
            % leaves it to the caller on purpose - its help says "The button
            % does that after its last question", so that a file which turns
            % out to be unreadable does not change the project's mind - and
            % the old window writes it in both of these callbacks
            % (electrodes_gui.m:1175 for the surfaces, :1293 for the
            % envelope). Without it CHECKPROJECTSTRUCTURE's 'MNI' stands: the
            % bottom bar would say MNI space over native coordinates, and
            % LABELPRESSED would ask IELEC.LABEL for MNI labels of them.
            if ismember(what, {'pial', 'envelope'})
                app.Project.currentSpace = 'Native';
                app.showAnatomySpace();
            end

            % A colour cache has one row per vertex of the surface it was
            % made for, so surfaces of a different size leave it describing
            % something that is not there.
            if ismember(what, {'pial', 'envelope'})
                app.rebuildCaches();
            end

            % the CT is half of what the planes show, so a new one has to
            % be blended in again before anything is drawn with it
            if strcmp(what, 'ct')
                app.Mixed = app.blendVolumes();
            end
            if ismember(what, {'ct', 'mask'})
                % The voxels on screen were chosen out of the CT that was
                % there, through the mask that was there. RESETTHRESHOLDS
                % works out the new numbers but cannot redraw from here -
                % the Localize controls do not exist while this tab is up -
                % and Localize re-thresholds on arrival only when there is
                % nothing drawn. So there has to be nothing drawn.
                app.Scatter = [];
                app.resetThresholds();
            end
            app.showMessage([said ' loaded.']);
            app.markFiles();
            app.redrawAll();
        end

        function rebuildCaches(app)
            %REBUILDCACHES  The colours again, for a project that moved.
            %
            %   A colour cache has one entry per voxel of the parcellation
            %   or per vertex of a surface, so anything that changes a
            %   volume's size or a surface's vertex count leaves it
            %   describing something that is no longer there.
            %   IELEC.COLOURCACHES is how the layer hands them back - it is
            %   there for exactly this, and for a new project.
            %
            %   It recomputes a whole parcellation, which is seconds, so it
            %   says so first: nothing else would explain the pause.
            app.showMessage('Working out the colours again...');
            drawnow;
            try
                [~, ~, app.Caches] = ielec.colourCaches( ...
                    [], app.Project, app.Work);
            catch err
                % No colours is better than the colours of something else.
                % A cache with the wrong number of rows does not raise
                % where it is used: MATLAB refuses the FaceVertexCData and
                % prints it to the command window, which is the one place
                % this window cannot show anything.
                app.Caches = struct();
                app.showMessage(['Could not work out the colours: ' ...
                    err.message]);
            end
        end

        function dummyMaskPressed(app)
            %DUMMYMASKPRESSED  A mask of ones, where there is no real one.
            %
            %   IELEC.DUMMYMASK replaces project.mask whatever is in it, and
            %   in the old window this was reachable only behind the CT
            %   flow's own confirmation (electrodes_gui.m:504). Asked for
            %   here instead, and only when there is something to lose.
            if ~app.hasProject(), return, end
            if has(app.Project, 'mask')
                answer = uiconfirm(app.UIFigure, ...
                    ['This project already has a brain mask. A mask of ' ...
                     'ones replaces it, and everything that reads the ' ...
                     'mask then reads the whole head.'], ...
                    'Use a mask of ones', ...
                    'Options', {'Replace it', 'Cancel'}, ...
                    'DefaultOption', 2, 'CancelOption', 2, 'Icon', 'warning');
                if ~strcmp(answer, 'Replace it'), return, end
            end
            try
                [app.Project, app.Work] = ielec.dummyMask( ...
                    [], app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end
            app.showMessage(['A mask of ones is in the project. ' ...
                'Anything that reads the mask now reads the whole head.']);
            app.markFiles();
            app.redrawAll();
        end

        function trimPressed(app)
            %TRIMPRESSED  Crop the volumes to what the mask covers.
            %
            %   IELEC.TRIMIMAGES says of itself, in capitals, that it
            %   cannot be undone, and the menu row this replaces was
            %   'Trim the images...' - the ellipsis promising a question.
            %   Here is the question.
            if ~app.hasProject(), return, end
            answer = uiconfirm(app.UIFigure, ...
                ['Trimming crops the MRI, the CT, the mask and the ' ...
                 'parcellation to the box the brain mask covers, with a ' ...
                 '10 mm margin. What falls outside is gone from the ' ...
                 'project and cannot be brought back. The files on disk ' ...
                 'are untouched, so a project can be built again from ' ...
                 'them.'], ...
                'Trim the images', ...
                'Options', {'Trim them', 'Cancel'}, ...
                'DefaultOption', 2, 'CancelOption', 2, 'Icon', 'warning');
            if ~strcmp(answer, 'Trim them'), return, end
            try
                [app.Project, app.Work, report] = ielec.trimImages( ...
                    [], app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end

            % the voxel the cursor is on is a voxel of a volume that has
            % just changed size, so it cannot be kept
            D = size(app.Project.T1.img);
            app.Voxel = round(D / 2);
            app.Mixed = app.blendVolumes();

            % REPORT.TRIMMED is not the test: IELEC.TRIMIMAGES names every
            % volume it indexed, whether or not the box was smaller than
            % the volume, so with an MRI in the project it is never empty.
            % What it was cropped to against what it was is the test.
            if isequal(report.after, report.before)
                app.showMessage('Nothing to trim: the box is already the volume.');
            else
                app.showMessage(sprintf( ...
                    'Trimmed %s to %d x %d x %d - %.0f%% of the volume kept.', ...
                    strjoin(report.trimmed, ', '), D, 100 * report.kept));
                % IELEC.TRIMIMAGES's own help, under THE COLOUR CACHES:
                % wmparcColors is one colour per voxel, it is not in the
                % project so it cannot be cropped there, and after a trim
                % it no longer matches the parcellation. Left alone it
                % paints one region's colours over another, at the wrong
                % scale, without raising anything.
                app.rebuildCaches();
            end
            app.markFiles();
            app.redrawAll();
        end

        function aboutPressed(app)
            %ABOUTPRESSED  What this is.
            uiconfirm(app.UIFigure, { ...
                'iElectrodes 2'
                ''
                'Localization of intracranial electrodes on CT and MRI.'
                'RITMO / FRONT Neurolab, University of Oslo.'
                ''
                ['This window is the frontend. What it does, it does ' ...
                 'through the ielec layer, so the science is the same ' ...
                 'whatever asks for it.']}, ...
                'About iElectrodes', 'Options', {'Close'}, 'Icon', 'info');
        end

        function yes = centreWanted(app)
            %CENTREWANTED  Is the Centre the surfaces box ticked?
            %
            %   True when the Project tab is not up to be asked, because
            %   that is what the old window recommended every time it
            %   asked (electrodes_gui.m:1076).
            yes = true;
            if isfield(app.Controls, 'centreSurfaces') && ...
                    isvalid(app.Controls.centreSurfaces)
                yes = logical(app.Controls.centreSurfaces.Value);
            end
        end

        function f = volumeFilter(~)
            %VOLUMEFILTER  The file types a volume is read from.
            f = {'*.nii;*.nii.gz;*.img;*.hdr', ...
                    'Volumes (*.nii, *.nii.gz, *.img)'
                 '*.*', 'All files'};
        end

        function buildEnvelopePressed(app)
            %BUILDENVELOPEPRESSED  Wrap the pial surfaces in a smooth one.
            if ~app.hasProject(), return, end

            % Building over one that is already there costs the same
            % minutes and throws away what was loaded or built before -
            % PUTSURFACES overwrites the four fields without asking - so
            % the one case where that can happen is the one that asks.
            if has(app.Project, 'vertices_SCE_R') || ...
                    has(app.Project, 'vertices_SCE_L')
                answer = uiconfirm(app.UIFigure, ...
                    ['This project already has an envelope. Building ' ...
                     'another replaces it, and takes minutes per ' ...
                     'hemisphere.'], 'Build the envelope', ...
                    'Options', {'Build it again', 'Cancel'}, ...
                    'DefaultOption', 2, 'CancelOption', 2);
                if ~strcmp(answer, 'Build it again'), return, end
            end

            % BUILDSCE rasterises each hemisphere and closes it with a
            % ball the size of the session's radius, which on a real brain
            % is minutes rather than seconds - measured at around four
            % minutes a hemisphere at radius 50. The window has no way to
            % show progress and MATLAB will not repaint while it runs, so
            % the one honest thing is to say so before it starts, and
            % flush the message so it is actually on screen.
            app.showMessage(['Building the envelope - this takes ' ...
                'minutes per hemisphere, and the window will not ' ...
                'respond while it runs.']);

            % DRAWNOW is what puts that message on screen, and it is also
            % an interruption point: a second click would otherwise run
            % nested here and build twice over. The button is held down
            % and restored whatever happens.
            button = app.Controls.buildNow;
            button.Enable = 'off';
            restore = onCleanup(@() set(button, 'Enable', 'on'));
            drawnow;

            try
                [app.Project, app.Work] = ielec.buildEnvelope( ...
                    [], app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end
            app.showMessage(sprintf( ...
                'Envelope built - %d and %d vertices.', ...
                size(fieldOrEmpty(app.Project, 'vertices_SCE_R'), 1), ...
                size(fieldOrEmpty(app.Project, 'vertices_SCE_L'), 1)));
            app.redrawAll();
        end

        function projectPressed(app)
            %PROJECTPRESSED  Carry the contacts onto the envelope.
            if ~app.hasProject(), return, end

            % what there is to do, before doing it: the layer reports it
            % and the old window asked the same question of its checkbox
            try
                [~, ~, before] = ielec.projectionState( ...
                    [], app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end
            if ~any(before.projectable)
                app.showMessage(['Nothing to project - a grid or a strip ' ...
                    'is carried onto the envelope, a depth electrode is ' ...
                    'not.']);
                return
            end

            % Everything already projected and nothing said would make
            % this press a no-op reported as a success:
            % IELEC.PROJECTARRAYS returns without doing anything unless it
            % is told to recalculate. Building a better envelope and
            % projecting onto it again is the ordinary reason to press
            % this twice, and the old window asked the same question
            % (electrodes_gui.m:3916).
            cfg = [];
            if any(before.alreadyDone)
                answer = uiconfirm(app.UIFigure, ...
                    sprintf(['%d array(s) already carry a projection. ' ...
                             'Do them again as well?'], ...
                            sum(before.alreadyDone)), ...
                    'Project the arrays', ...
                    'Options', {'All of them', 'Only the new ones', 'Cancel'}, ...
                    'DefaultOption', 2, 'CancelOption', 3);
                switch answer
                    case 'All of them',      cfg.recalculateAll = true;
                    case 'Only the new ones' % the layer's own default
                    otherwise,               return
                end
            end

            try
                [app.Project, app.Work] = ielec.projectArrays( ...
                    cfg, app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end
            [~, ~, after] = ielec.projectionState([], app.Project, app.Work);
            app.showMessage(sprintf( ...
                '%d of %d projectable array(s) now carry a projection.', ...
                sum(after.alreadyDone & after.projectable), ...
                sum(after.projectable)));
            app.redrawAll();
        end

        function fillArrayTable(app)
            %FILLARRAYTABLE  Every localized array, one to a row.
            %
            %   The contact table below shows one array at a time; this is
            %   the list it is one of. Name, kind and how many contacts -
            %   the three things that tell two arrays apart at a glance.
            if ~isfield(app.Controls, 'arrayTable') || ...
                    ~isvalid(app.Controls.arrayTable)
                return
            end
            arrays = fieldOrEmpty(app.Project, 'electrodes');
            rows = cell(numel(arrays), 3);
            for k = 1:numel(arrays)
                a = arrays{k};
                rows{k,1} = fieldOrText(a, 'Name');
                rows{k,2} = fieldOrText(a, 'Type');
                rows{k,3} = numel(fieldOrEmpty(a, 'x'));
            end
            app.Controls.arrayTable.Data = rows;

            % and the row for the array the rest of the window is showing
            i = app.selectedArray();
            if i >= 1 && i <= numel(arrays)
                app.Controls.arrayTable.Selection = i;
            end
        end

        function i = selectedArray(app)
            %SELECTEDARRAY  Which array the window is showing, or 0.
            i = 0;
            if isfield(app.Work, 'selection') && ...
                    isfield(app.Work.selection, 'array')
                i = app.Work.selection.array;
            end
        end

        function selectArray(app, i)
            %SELECTARRAY  Show array I, and start at its first contact.
            %
            %   The two move together. The old window never sets one
            %   without the other - electrodes_gui.m:3499, :4282, :4128 -
            %   and nothing here reads selection.contact yet, which is
            %   exactly why it is worth setting now rather than when
            %   something does and finds it pointing into another array.
            app.Work.selection.array = i;
            if i >= 1
                app.Work.selection.contact = 1;
            else
                app.Work.selection.contact = 0;
            end
        end

        function arrayPicked(app, src)
            %ARRAYPICKED  Show the array whose row was clicked.
            if isempty(src.Selection), return, end
            app.selectArray(src.Selection(1));
            app.showSelectedName();
            app.fillContactTable();
            app.redrawAll();
        end

        function showSelectedName(app)
            %SHOWSELECTEDNAME  Put the array's own name in the box.
            if ~isfield(app.Controls, 'baseName') || ...
                    ~isvalid(app.Controls.baseName)
                return
            end
            arrays = fieldOrEmpty(app.Project, 'electrodes');
            i = app.selectedArray();
            if i >= 1 && i <= numel(arrays)
                app.Controls.baseName.Value = fieldOrText(arrays{i}, 'Name');
            else
                app.Controls.baseName.Value = '';
            end
        end

        function reorderPressed(app, change)
            %REORDERPRESSED  Change which contact of the array is which.
            %
            %   The five of IELEC.REORDERARRAY that are a named change.
            %   The sixth, 'order', is an order given contact by contact -
            %   that is the Index by hand button, INDEXBYHANDPRESSED.
            %
            %   What the contacts are called does not move with them: the
            %   labels stay where they are and the coordinates are what is
            %   reordered, which is what makes this the fix for an array
            %   that came out numbered the wrong way round.
            if ~app.hasProject(), return, end
            i = app.selectedArray();
            if i < 1 || i > numel(fieldOrEmpty(app.Project, 'electrodes'))
                app.showMessage('Choose an array in the list first.');
                return
            end

            try
                [app.Project, app.Work] = ielec.reorderArray( ...
                    struct('index', i, 'change', change), ...
                    app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end

            a = app.Project.electrodes{i};
            said = sprintf('%s reordered - %s', fieldOrText(a, 'Name'), change);
            % Guarded the way LATTICEFOR guards the same two fields, and
            % for the same reason: CHECKELECTRODESTRUCTURE fills rows in
            % only when the field is absent, so an empty one survives, and
            % 'reverse' is the one change IELEC.REORDERARRAY does not read
            % the layout for - it is the change meant for an array that
            % never had rows and columns set. This line runs after the
            % array has already been changed, so raising here would leave
            % the contacts reordered with the table and the two views
            % still drawing the order from before. An array that cannot
            % say its size says the change alone.
            r = fieldOrNumber(a, 'rows');
            k = fieldOrNumber(a, 'columns');
            if ~isempty(r) && ~isempty(k) && r >= 1 && k >= 1
                said = sprintf('%s, %d by %d', said, r, k);
            end
            app.showMessage([said '.']);
            app.fillContactTable();
            app.redrawAll();
        end

        function indexByHandPressed(app)
            %INDEXBYHANDPRESSED  Put the contacts in an order given by hand.
            %
            %   IELEC.REORDERARRAY's sixth change. The other five are a
            %   named turn or mirror, and between them they reach eight of
            %   a square grid's orders and only four of a rectangle's -
            %   IELEC.REORDERARRAY refuses a quarter turn unless the array
            %   is square, which leaves the two mirrors and the reverse.
            %   This one is any permutation at all, so it is what is left
            %   for an array that came out in an order no turn reaches.
            if ~app.hasProject(), return, end
            i = app.selectedArray();
            arrays = fieldOrEmpty(app.Project, 'electrodes');
            if i < 1 || i > numel(arrays)
                app.showMessage('Choose an array in the list first.');
                return
            end

            a = arrays{i};
            name = fieldOrText(a, 'Name');
            if isempty(name), name = 'the array'; end

            n = numel(a.x);
            if n < 2
                app.showMessage(sprintf( ...
                    'An array of %d contacts has only one order.', n));
                return
            end
            labels = fieldOrEmpty(a, 'ch_label');
            if ~iscell(labels) || numel(labels) ~= n
                % an array can reach here before it has been named
                labels = repmat({'(unnamed)'}, n, 1);
            end

            [order, how] = app.askContactOrder(labels, name);
            if isempty(order)
                % closing the dialog is not an outcome worth reporting,
                % and the old window was silent on Cancel too. Moving
                % nothing and then pressing Reorder is worth a word,
                % because that one looks like it did something.
                if strcmp(how, 'unchanged')
                    app.showMessage('The order was left as it was.');
                end
                return
            end

            try
                [app.Project, app.Work] = ielec.reorderArray( ...
                    struct('index', i, 'change', 'order', 'order', order), ...
                    app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end

            moved = sum(order(:)' ~= 1:n);
            app.showMessage(sprintf( ...
                '%s reordered by hand - %d of %d contacts moved.', ...
                name, moved, n));
            app.fillContactTable();
            app.redrawAll();
        end

        function [order, how] = askContactOrder(app, labels, name)
            %ASKCONTACTORDER  The contacts in a list, to be put in order.
            %
            %   order = app.askContactOrder(labels, name) shows the
            %   array's contacts in the order they are in and lets one be
            %   moved up or down. It gives back the order in
            %   IELEC.REORDERARRAY's convention - the contact at position
            %   i afterwards is the one that was at order(i) - and HOW,
            %   which is 'reordered', 'unchanged' if nothing was moved, or
            %   'cancelled' if Cancel was pressed or the window was
            %   closed. ORDER is empty for both of the last two, so the
            %   caller only needs HOW to tell them apart.
            %
            %   The list reads as positions: the number is the place, and
            %   the name beside it is which contact is in that place now.
            %   That is the way round the reorder works. The names stay
            %   with their positions and the coordinates are what move,
            %   which is what makes this the repair for an array numbered
            %   the wrong way round rather than a renaming.
            %
            %   This is the interaction MOVELIST gave the old window, and
            %   it gives back the same permutation, so the layer is
            %   called with what it was called with before.
            t     = app.Theme;
            n     = numel(labels);
            live  = (1:n)';     % LIVE(i) is the contact now shown at row i
            order = [];
            how   = 'cancelled';

            d = uifigure('Name', ['Index by hand - ' name], ...
                'WindowStyle', 'modal', 'Resize', 'off', 'Visible', 'off');

            % Until it is shown the dialog has no frame to be closed by,
            % so anything that raises while it is being built would leave
            % a modal figure behind that nothing can reach. The file's own
            % idiom for that is ONCLEANUP, and it serves for the ordinary
            % ending as well.
            closeIt = onCleanup(@() delete(d(isvalid(d))));
            wh  = [360 480];
            own = app.UIFigure.Position;
            d.Position = [own(1) + round((own(3) - wh(1)) / 2), ...
                          own(2) + round((own(4) - wh(2)) / 2), wh];
            d.Color = t.bg;

            g = uigridlayout(d, [3 2]);
            g.RowHeight     = {'fit', '1x', 'fit'};
            g.ColumnWidth   = {'1x', 104};
            g.Padding       = [12 12 12 12];
            g.RowSpacing    = 10;
            g.ColumnSpacing = 10;

            says = uilabel(g, 'Text', sprintf([ ...
                'Move a contact to the position it should have. The %d ' ...
                'names stay where they are - it is the coordinates that ' ...
                'move.'], n));
            says.Layout.Row    = 1;
            says.Layout.Column = [1 2];
            says.WordWrap      = 'on';

            lb = uilistbox(g, 'Items', rowText(), 'Multiselect', 'off');
            lb.Layout.Row    = 2;
            lb.Layout.Column = 1;
            lb.ValueIndex    = 1;
            lb.FontName      = t.monoFont;

            side = uigridlayout(g, [4 1]);
            side.Layout.Row    = 2;
            side.Layout.Column = 2;
            side.RowHeight     = {30, 30, 30, '1x'};
            side.ColumnWidth   = {'1x'};
            side.Padding       = [0 0 0 0];
            side.RowSpacing    = 6;
            uibutton(side, 'Text', 'Move up', ...
                'ButtonPushedFcn', @(~,~) move(-1));
            uibutton(side, 'Text', 'Move down', ...
                'ButtonPushedFcn', @(~,~) move(+1));
            uibutton(side, 'Text', 'Reset', ...
                'ButtonPushedFcn', @(~,~) startAgain());

            foot = uigridlayout(g, [1 3]);
            foot.Layout.Row    = 3;
            foot.Layout.Column = [1 2];
            foot.ColumnWidth   = {'1x', 104, 104};
            foot.RowHeight     = {32};
            foot.Padding       = [0 0 0 0];
            foot.ColumnSpacing = 8;
            no = uibutton(foot, 'Text', 'Cancel', ...
                'ButtonPushedFcn', @(~,~) finish(false));
            no.Layout.Column = 2;
            yes = uibutton(foot, 'Text', 'Reorder', ...
                'ButtonPushedFcn', @(~,~) finish(true));
            yes.Layout.Column = 3;
            yes.Tag = 'accent';

            % a modal window closed by its frame has to give the main
            % window back, so closing it is Cancel
            d.CloseRequestFcn = @(~,~) finish(false);

            app.themeTree(d, t);
            % THEMETREE gives every grid the panel face, which is right
            % for a grid inside a panel and wrong for the one that is the
            % window. APPLYTHEME puts the window's own structural grids
            % back to the page colour afterwards, and this is that line.
            g.BackgroundColor = t.bg;
            d.Visible = 'on';
            uiwait(d);

            function txt = rowText()
                % the position, then whoever is in it. The number makes
                % every line different, which a list of contacts that
                % have not been named yet would not be.
                txt = cell(n, 1);
                for k = 1:n
                    txt{k} = sprintf('%3d.  %s', k, labels{live(k)});
                end
            end

            function refresh(pick)
                lb.Items      = rowText();
                lb.ValueIndex = max(1, min(n, pick));
            end

            function move(by)
                v = lb.ValueIndex;
                w = v + by;
                if w < 1 || w > n, return, end
                live([v w]) = live([w v]);
                refresh(w);          % the selection follows what it moved
            end

            function startAgain()
                live = (1:n)';
                refresh(lb.ValueIndex);
            end

            function finish(take)
                % nothing moved is not a reorder: the layer takes an
                % identity permutation quite happily, but it would go into
                % PROJECT.HISTORY as a reorder that reordered nothing
                if ~take
                    order = [];
                    how   = 'cancelled';
                elseif isequal(live(:)', 1:n)
                    order = [];
                    how   = 'unchanged';
                else
                    order = live;
                    how   = 'reordered';
                end
                uiresume(d);
            end
        end

        function namePressed(app)
            %NAMEPRESSED  Give the selected array the name in the box.
            if ~app.hasProject(), return, end
            i = app.selectedArray();
            if i < 1 || i > numel(fieldOrEmpty(app.Project, 'electrodes'))
                % the same answer REMOVEARRAYPRESSED gives. Without it the
                % layer answers instead, and it answers in cfg fields.
                app.showMessage('Choose an array in the list first.');
                return
            end
            try
                [app.Project, app.Work] = ielec.nameContacts( ...
                    struct('index', i, ...
                           'baseName', app.Controls.baseName.Value), ...
                    app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end
            a = app.Project.electrodes{i};
            app.showMessage(sprintf('Array %d is %s now - %s1 to %s%d.', ...
                i, a.Name, a.Name, a.Name, numel(a.x)));
            app.fillArrayTable();
            app.fillContactTable();
            app.redrawAll();
        end

        function removeArrayPressed(app)
            %REMOVEARRAYPRESSED  Take the selected array out of the project.
            if ~app.hasProject(), return, end
            i = app.selectedArray();
            arrays = fieldOrEmpty(app.Project, 'electrodes');
            if i < 1 || i > numel(arrays)
                app.showMessage('Choose an array in the list first.');
                return
            end
            gone = fieldOrText(arrays{i}, 'Name');

            % An array is work that was done, and the layer keeps no undo
            % for it the way it does for the contacts in progress, so this
            % is the one thing in the window that asks first.
            answer = uiconfirm(app.UIFigure, ...
                sprintf('Remove %s and its %d contacts from the project?', ...
                        gone, numel(fieldOrEmpty(arrays{i}, 'x'))), ...
                'Remove array', 'Options', {'Remove', 'Cancel'}, ...
                'DefaultOption', 2, 'CancelOption', 2, 'Icon', 'warning');
            if ~strcmp(answer, 'Remove'), return, end

            try
                [app.Project, app.Work, next] = ielec.deleteArray( ...
                    struct('index', i), app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end
            % which array to show next is the layer's answer, not a guess
            app.selectArray(next);
            app.showMessage(sprintf('%s removed - %d array(s) left.', ...
                gone, numel(fieldOrEmpty(app.Project, 'electrodes'))));
            app.fillArrayTable();
            app.showSelectedName();
            app.fillContactTable();
            app.redrawAll();
        end

        function fillContactTable(app)
            % One array at a time, the one that is selected - which is how
            % the work goes, contact by contact down a single array.
            arrays = fieldOrEmpty(app.Project, 'electrodes');
            i = 0;
            if isfield(app.Work, 'selection') && ...
                    isfield(app.Work.selection, 'array')
                i = app.Work.selection.array;
            end
            if i < 1 || i > numel(arrays)
                app.ContactTable.Data = cell(0,4);
                app.setSectionTitle('contacts', 'Contacts');
                return
            end

            a = arrays{i};
            n = numel(a.x);
            rows = cell(n, 4);
            for k = 1:n
                if isfield(a, 'ch_label') && numel(a.ch_label) >= k
                    rows{k,1} = a.ch_label{k};
                else
                    rows{k,1} = sprintf('%s%d', a.Name, k);
                end
                % one decimal of a millimetre, which is what the coordinate
                % boxes have always shown; written out rather than left to
                % the table, which prints four digits the number has not got
                rows{k,2} = sprintf('%.1f', a.x(k));
                rows{k,3} = sprintf('%.1f', a.y(k));
                rows{k,4} = sprintf('%.1f', a.z(k));
            end
            app.ContactTable.Data = rows;
            app.setSectionTitle('contacts', ['Contacts - ' a.Name]);
        end

        function planeClicked(app, pl)
            %PLANECLICKED  Move the cursor to where a 2-D view was clicked.
            %
            %   A view fixes one coordinate and the click gives the other
            %   two - which two is IELVIEW.VOXELFROMPLANECLICK's business,
            %   not this window's, which is the point of it being there.
            %
            %   The two the click gives come straight off the axes because
            %   the slice was drawn in voxel coordinates: the same reason
            %   the contact markers go on unconverted.
            if isempty(app.Mixed), return, end
            ax = app.Views.(app.planeName(pl)).axes;
            cp = ax.CurrentPoint;
            app.goTo(ielview.voxelFromPlaneClick(pl, app.Voxel(pl), ...
                                                 round(cp(1,1:2))));
        end

        function name = planeName(~, pl)
            % plane 1, 2, 3 are the X, Y and Z views - the order
            % electrodes_gui.m's planeAxes has always used
            names = {'xPlane', 'yPlane', 'zPlane'};
            name  = names{pl};
        end

        function draw3D(app)
            %DRAW3D  The surfaces and the contacts, in space.
            ax = app.Views.threeD.axes;

            % Where the camera is now, before the drawing throws it away.
            % A redraw happens for every checkbox, every added contact and
            % every move of the cursor; none of those is a reason to undo
            % a view the user turned or zoomed by hand.
            keep = [];
            if ~app.FrameNext && ~isempty(ax.Children)
                keep = struct('pos', ax.CameraPosition, ...
                              'tgt', ax.CameraTarget, ...
                              'up',  ax.CameraUpVector, ...
                              'va',  ax.CameraViewAngle, ...
                              'x',   ax.XLim, 'y', ax.YLim, 'z', ax.ZLim);
            end

            cla(ax);
            if isempty(app.Mixed)
                app.Views.threeD.caption.Text = 'nothing to show';
                return
            end

            app.SphereCount = 0;

            % a 3-D view that cannot be turned is a picture, not a view
            enableDefaultInteractivity(ax);
            ax.Interactions = [rotateInteraction, zoomInteraction];

            hold(ax, 'on');
            c      = defaultColors();
            shown  = 0;

            if app.checked('slicePlanes')
                shown = shown + app.drawSlicePlanes(ax);
            end

            if app.checked('pial')
                withAtlas = app.checked('atlasSurface');
                shown = shown + app.patchHemisphere(ax, 'R', withAtlas, 'pial');
                shown = shown + app.patchHemisphere(ax, 'L', withAtlas, 'pial');
            end
            if app.checked('envelope3d')
                shown = shown + app.patchHemisphere(ax, 'R', false, 'envelope');
                shown = shown + app.patchHemisphere(ax, 'L', false, 'envelope');
            end

            arrays = fieldOrEmpty(app.Project, 'electrodes');
            for k = 1:numel(arrays)
                a = arrays{k};
                if ~isfield(a, 'x') || isempty(a.x), continue, end
                if strcmp(a.Type, 'grid')
                    col = c.electrodesGrid3D;
                else
                    col = c.electrodesDepth3D;
                end
                [cx, cy, cz] = app.contactCoords(a);
                app.drawContacts3D(ax, cx, cy, cz, col, a.Type);

                % The lines between neighbouring contacts, which is what
                % makes an array read as an array rather than as loose
                % dots: a grid comes out as a lattice and a depth
                % electrode as its own shaft. The old window draws these
                % and this one did not, which is most of why its contacts
                % could not be made out. Same function, same colours.
                if strcmp(a.Type, 'grid')
                    lineCol = c.cylColorGrid;
                else
                    lineCol = c.cylColorDepth;
                end
                app.latticeFor(ax, [cx(:) cy(:) cz(:)], a, lineCol);

                if app.checked('contactLabels') && isfield(a, 'ch_label')
                    text(ax, cx, cy, cz, a.ch_label, ...
                        'Color', c.labelsColor, 'FontSize', c.labelsFontSize);
                end
                shown = shown + 1;
            end

            % A planned target is not a contact that exists, so it is
            % drawn apart from one and can be put away. The old window
            % keeps a box for this; the design notes do not, which is how
            % a view ends up full of green that reads as electrodes sitting
            % off the brain when it is a plan.
            % the contacts being built, before they are an array
            t = app.Theme;
            gs = fieldOrNumeric(app.Work, 'GS');
            if ~isempty(gs)
                app.drawContacts3D(ax, gs(:,1), gs(:,2), gs(:,3), t.dot);
                shown = shown + 1;
            end
            an = fieldOrNumeric(app.Work, 'anchors');
            if ~isempty(an)
                app.drawContacts3D(ax, an(:,1), an(:,2), an(:,3), t.dotSel);
                shown = shown + 1;
            end

            targets = fieldOrEmpty(app.Project, 'targets');
            if app.checked('planned')
                for k = 1:numel(targets)
                    t = targets{k};
                    if ~isfield(t, 'x') || isempty(t.x), continue, end
                    [tx, ty, tz] = app.targetCoords(t);
                    % a planning file is not normalised on the way in,
                    % so it can reach here without a Type at all
                    kind = '';
                    if isfield(t, 'Type'), kind = t.Type; end
                    app.drawContacts3D(ax, tx, ty, tz, c.target3D, kind);
                    app.latticeFor(ax, [tx(:) ty(:) tz(:)], t, c.cylColorTargets);
                    shown = shown + 1;
                end
            end

            hold(ax, 'off');
            if shown == 0
                app.Views.threeD.caption.Text = 'nothing to show';
                return
            end

            ax.Clipping = 'on';
            ax.XTick = []; ax.YTick = []; ax.ZTick = [];

            if isempty(keep)
                % AXIS IMAGE fits everything in, and what is furthest out
                % is usually an unfitted planned array, sitting where a
                % hand left it rather than on the brain, so the brain ends
                % up small in the middle of its own view. Frame on the surfaces instead: a box around them,
                % which puts the brain the same size in the view whichever
                % surface is drawn, and leaves what is outside it outside.
                axis(ax, 'image');

                % The old window's own opening view, and now this one's.
                % Aiming the camera at the middle of the contacts was
                % tried instead and was worse in practice: on a patient
                % whose arrays sit forward it opens looking at the front
                % of the head, where the brain is at its narrowest and
                % fills least of the view.
                view(ax, -135, 25);

                % Only a draw that actually framed counts as one. With no
                % surface drawn there is no box to frame on, and clearing
                % the flag anyway would keep the limits AXIS IMAGE left -
                % so a hemisphere switched on afterwards would be clipped
                % to a box that was measured without it.
                if app.frameOnSurfaces(ax)
                    app.FrameNext = false;
                end
            else
                % and put back the one the user left. The aspect ratio goes
                % first: it is what keeps the shape honest, and the limits
                % mean something different without it.
                ax.DataAspectRatio = [1 1 1];
                ax.XLim = keep.x; ax.YLim = keep.y; ax.ZLim = keep.z;
                ax.CameraPosition  = keep.pos;
                ax.CameraTarget    = keep.tgt;
                ax.CameraUpVector  = keep.up;
                ax.CameraViewAngle = keep.va;
            end

            % Perspective, because a brain under parallel projection reads
            % as a diagram of a brain: the far side comes out the same size
            % as the near one and the depth goes out of it.
            ax.Projection = 'perspective';

            app.lightRig(ax);
            app.drawPickMarker(ax);
            app.Views.threeD.caption.Text = sprintf('%d arrays - %d planned', ...
                numel(arrays), numel(targets));
        end

        function surfaceClicked(app, src)
            %SURFACECLICKED  Take a slice where the brain was clicked.
            %
            %   "Pick a slice off the brain and see it in the 2-D views" -
            %   which is this, in one step: the point clicked becomes the
            %   cursor, and the three 2-D views are already drawn at the
            %   cursor.
            %
            %   HOW THE POINT IS FOUND
            %
            %   A click gives a line through the scene, not a point:
            %   ax.CurrentPoint is where that line enters and leaves. What
            %   is wanted is where it first meets the surface. Rather than
            %   intersect a quarter of a million triangles, take the
            %   vertices lying within a few millimetres of the line and
            %   keep the one nearest the camera - on a mesh whose faces are
            %   about a millimetre across, the nearest vertex to the ray is
            %   the point to within the size of a face, and a contact is
            %   bigger than that.
            if ~app.checked('pickSlice'), return, end

            ax = ancestor(src, 'axes');
            cp = ax.CurrentPoint;            % [near; far] on the view line
            p0 = cp(1,:);
            dir = cp(2,:) - p0;
            dir = dir / norm(dir);

            k = ielview.nearestOnRay(src.Vertices, p0, dir, 3);
            if isempty(k)
                app.showMessage('Nothing on the surface under that click.');
                return
            end

            app.PickPoint = src.Vertices(k,:);
            app.goTo(AnatSpace2Mesh(app.PickPoint, app.Project.S2));
            % GOTO redraws the 3-D view only when the slice planes are on,
            % and they start off - so without this the marker that says
            % where the slice was taken appears later, when something else
            % happens to redraw
            app.draw3D();
            app.showMessage(sprintf('Slice taken at x %.1f  y %.1f  z %.1f', ...
                app.PickPoint));
        end

        function txt = statusLine(app)
            %STATUSLINE  What the project has, at a glance.
            %
            %   Six things, and the same six before a project is open as
            %   after. It used to be built with six and then replaced with
            %   three, so atlas, pial and envelope - the three that differ
            %   between one project and the next - vanished the moment a
            %   project was opened.
            dot = [' ' char(183) ' '];
            if isempty(fieldnames(app.Project)) || ...
                    ~isfield(app.Project, 'currentSpace')
                % before a project is open, do not assert a space
                txt = strjoin({'no project', 'MRI --', 'CT --', ...
                    'atlas --', 'pial --', 'envelope --'}, dot);
                return
            end
            txt = strjoin({ ...
                [app.Project.currentSpace ' space'], ...
                ['MRI '      tick(~isempty(app.Project.T1))], ...
                ['CT '       tick(has(app.Project, 'TAC'))], ...
                ['atlas '    tick(has(app.Project, 'wmparc'))], ...
                ['pial '     tick(has(app.Project, 'verticesR') || ...
                                  has(app.Project, 'verticesL'))], ...
                ['envelope ' tick(has(app.Project, 'vertices_SCE_R') || ...
                                  has(app.Project, 'vertices_SCE_L'))]}, dot);
        end

        function lines = cursorLabel(app, crd)
            %CURSORLABEL  What the atlas calls the place the cursor is in.
            %
            %   The design notes ask for the coordinates AND the
            %   anatomical label in this box, always visible.
            %   IELEC.POINTLABEL answers it, and its own help says this
            %   box is what it was written for: one call, one point,
            %   because the cursor moves often. 1.020 asks it in the same
            %   place, at the end of its own redraw
            %   (electrodes_gui.m:1828-1839), and this is the same two
            %   lines with the cases it leaves out filled in.
            %
            %   WHAT TO WRITE WHEN NOTHING CAN ANSWER is the frontend's
            %   question, which is why the layer reports report.source
            %   instead of deciding (IELEC.POINTLABEL's help, and
            %   docs/API_LAYER.md rule 2). Five cases, none of them a
            %   fault of the user's:
            %
            %     no atlas at all     report.source 'none': no
            %                         parcellation, and not MNI space.
            %                         1.020's own words for it, kept
            %                         (electrodes_gui.m:1837)
            %     MNI with no atlas   ielec:noAtlas, because the
            %                         Harvard-Oxford atlas is not in work
            %                         and nothing in this window puts it
            %                         there. Not only a project that
            %                         really is in MNI space: a project
            %                         with no surfaces loaded says MNI
            %                         too, parcellation or no
            %                         parcellation - see docs/TODO.md
            %     too near the edge   MATLAB:badsubscript out of
            %                         ANATOMICLABELFS, which reads a cube
            %                         of +/- the radius around the voxel
            %                         and does not clamp it to the
            %                         volume. Measured on the example:
            %                         every voxel within 2 of a face, so
            %                         the corner of a 2-D view and the
            %                         first two slices of every plane
            %     outside the atlas   the layer answers the empty string.
            %                         Only ANATOMICLABEL does that, the
            %                         MNI branch, so this window cannot
            %                         reach it yet - the guard is here
            %                         for when it can
            %     a real fault        anything else: a coordinate the
            %                         layer refuses, a parcellation it
            %                         cannot read
            %
            %   None of them may raise out of here: this runs on every
            %   move of the cursor and every change of slice, and
            %   REDRAWPLANES still has the crosshairs, the contact table
            %   and the status line to draw after it. Nor may any of them
            %   write to the message area, which would fill with one line
            %   per pixel the cursor moves. So the box says what it knows
            %   and nothing else does - but the last case keeps its
            %   identifier, because a box with no label and a box that
            %   could not ask are not the same thing to whoever has to
            %   find out why.
            %
            %   What this cannot quieten is the backend: ANATOMICLABELFS
            %   calls WARNING with no identifier when a value is missing
            %   from the LUT, so a parcellation that does not match its
            %   LUT prints to the command window once per cursor move.
            %   1.020 called the same function in the same place, so it
            %   is not new, and it is not switchable off from here.
            try
                [~, ~, report] = ielec.pointLabel( ...
                    struct('coordinate', crd), app.Project, app.Work);
            catch err
                switch err.identifier
                    case 'ielec:noAtlas'
                        lines = {'No MNI atlas loaded'};
                    case 'MATLAB:badsubscript'
                        lines = {'(too near the edge of the volume)'};
                    otherwise
                        lines = {sprintf('(no label: %s)', err.identifier)};
                end
                return
            end
            if strcmp(report.source, 'none')
                lines = {'No Native Atlas loaded'};   % 1.020's own words
            else
                lines = app.labelLines(report.label);
            end
        end

        function lines = labelLines(~, label)
            %LABELLINES  One point's answer, a line per region.
            %
            %   IELEC.POINTLABEL answers a cell with one row per point,
            %   and a row has more than one column when the atlas was
            %   asked for probabilities rather than for the most common
            %   label. That is work.options.atlasLabelingMode, which
            %   comes from the configuration file and which nothing in
            %   this window writes to - the Anatomy tab's own boxes are
            %   read into IELEC.LABEL's cfg and never back into work, so
            %   the box and that tab can disagree. It is written down in
            %   docs/TODO.md.
            %
            %   Each column is already a string in that mode:
            %   ANATOMICLABELFS writes them as "44% Right-Hippocampus",
            %   one per region above work.options.atlasLabelingMinProb,
            %   which is 0.2 and so allows five.
            %
            %   ONE PER LINE, which is why this answers a cell and not a
            %   string. They are all the answer in that mode, and the box
            %   is 260 points wide with no word wrap: measured on the
            %   example, contact 4 of array TR reports three regions and
            %   71 characters, of which about forty would have shown on
            %   one line and the rest would have been cut off without a
            %   sign. 1.020 handed the cell straight to a static text,
            %   which is one line per entry, so this is also what it
            %   looked like there. The foot row is 120 points and holds
            %   four lines with the coordinates above them; a point
            %   reporting five regions loses the last, which is the row's
            %   height rather than this function's doing.
            if ~iscell(label) || isempty(label)
                lines = {'(outside the atlas)'};
                return
            end
            bits = label(1, :);
            keep = cellfun(@(v) (ischar(v) || isstring(v)) && ...
                                strlength(string(v)) > 0, bits);
            bits = cellfun(@(v) char(v), bits(keep), 'UniformOutput', false);
            if isempty(bits)
                lines = {'(outside the atlas)'};
            else
                lines = reshape(bits, [], 1);
            end
        end

        function txt = countLine(app)
            txt = sprintf('%d arrays %s %d contacts %s %d planned', ...
                numel(fieldOrEmpty(app.Project, 'electrodes')), char(183), ...
                countContacts(app.Project), char(183), ...
                numel(fieldOrEmpty(app.Project, 'targets')));
        end

        function drawPickMarker(app, ax)
            % where the last click landed, so a taken slice can be seen to
            % have been taken
            if isempty(app.PickPoint), return, end
            t = app.Theme;
            line(ax, app.PickPoint(1), app.PickPoint(2), app.PickPoint(3), ...
                'Marker', 'o', 'MarkerSize', 9, 'LineWidth', 2, ...
                'Color', t.cross, 'LineStyle', 'none', ...
                'PickableParts', 'none');
        end

        function r = contactRadius(app, kind)
            %CONTACTRADIUS  How big to draw a contact, in millimetres.
            %
            %   SPHERES draws every contact 2 mm across the radius, which
            %   is a marker: it can be seen at any zoom and on any array.
            %   TRUE SIZE draws the contact at the size the electrode
            %   really is, which is not the same for the two kinds:
            %
            %     subdural grid or strip   2.3 mm across the exposed face
            %     depth (SEEG) contact     0.8 mm across
            %
            %   These are typical clinical values, not measurements of this
            %   patient's electrodes: the project structure carries no
            %   contact dimensions at all (CHECKELECTRODESTRUCTURE), so
            %   there is nothing in the file to read them from. What the
            %   file does say is the kind, and the spacing confirms it -
            %   the example's grid and strip are 10 mm apart and its two
            %   depth electrodes 5 mm, which is subdural and SEEG. Written
            %   down in docs/TODO.md as the thing to record properly.
            if ~strcmp(app.contactShape(), 'True size')
                r = 2;
                return
            end
            if strcmp(kind, 'depth')
                r = 0.4;
            else
                r = 1.15;
            end
        end

        function drawContacts3D(app, ax, x, y, z, col, kind)
            %DRAWCONTACTS3D  Contacts, as dots or as spheres.
            %
            %   A dot is a flat disc that the lights do not touch, the same
            %   size however far away it is, and it reads as a marker on a
            %   plot. A sphere is a thing in the room: it takes the light
            %   the brain takes, it shrinks with distance, and it is hidden
            %   by what is in front of it. That is most of the difference
            %   between a plot of a brain and a picture of one.
            %
            %   The radius is in millimetres, so a contact is shown at a
            %   size rather than at a number of pixels and shrinks with
            %   distance like everything else. 2 mm is a marker, not a
            %   measurement: an exposed subdural contact is about that
            %   across, and a depth contact is smaller, but one size that
            %   can be seen beats two that cannot.
            if nargin < 7, kind = ''; end
            x = x(:); y = y(:); z = z(:);

            if strcmp(app.contactShape(), 'Dots') || ...
                    numel(x) + app.SphereCount > 600
                % Dots, either because they were asked for or because a
                % sphere each would be hundreds of surfaces - a planning
                % grid can hold a lot of points, and a view that takes
                % seconds to turn is worse than a flat marker.
                c = defaultColors();
                scatter3(ax, x, y, z, c.electrodesSize3D, col, ...
                    c.electrodesMarker3D, 'filled');
                return
            end

            [ux, uy, uz] = sphere(14);
            r = app.contactRadius(kind);
            for i = 1:numel(x)
                h = surface(ax, x(i) + r*ux, y(i) + r*uy, z(i) + r*uz, ...
                    'FaceColor', col, 'EdgeColor', 'none', ...
                    'FaceLighting', 'gouraud', 'PickableParts', 'none');
                h.AmbientStrength          = 0.30;
                h.DiffuseStrength          = 0.80;
                h.SpecularStrength         = 0.45;
                h.SpecularExponent         = 12;
                h.SpecularColorReflectance = 0.3;
            end
            app.SphereCount = app.SphereCount + numel(x);
        end

        function [x, y, z] = targetCoords(~, target)
            %TARGETCOORDS  Where to draw a planned array.
            %
            %   A planned grid is put on the surface by hand and then
            %   fitted to it, and the fit is what the toolbox keeps in
            %   target.projection. The old window draws the fit whenever
            %   there is one and offers no choice about it - a plan that
            %   has been fitted is the fitted plan - and only a target that
            %   has never been fitted is drawn where it was first put.
            %
            %   This is not the rule for a localized array. There, where
            %   the contact was found and where it projects are two
            %   different claims about a real electrode, and which one is
            %   on screen is the Projected box's to say. A planned grid has
            %   no found position to compete with the fitted one.
            %
            %   Measured on the example: drawn as planned, its six targets
            %   stand up to 23 mm off the brain; drawn as fitted, every one
            %   of them is 0.0 mm from the envelope.
            x = target.x; y = target.y; z = target.z;

            % ISCELL as well as ISEMPTY: a projection read straight out of
            % an older planning file is a struct, not a cell, and brace
            % indexing one raises. CHECKELECTRODESTRUCTURE converts it, and
            % everything the window has seen so far has been through that -
            % but IELEC.LOADTARGETS does not normalise, so the day the Load
            % planning button is wired, one would arrive here as a struct.
            if ~isfield(target, 'projection') || ~iscell(target.projection) ...
                    || isempty(target.projection)
                return
            end
            fit = target.projection{1};
            if ~isfield(fit, 'x') || ~isfield(fit, 'y') || ~isfield(fit, 'z')
                return
            end
            if isempty(fit.x) || numel(fit.x) ~= numel(x)
                % A fit with a different number of contacts is not this
                % array's fit. The old window would draw it anyway and then
                % reshape it by this array's rows and columns; what comes
                % of that is either a wrong lattice or an error. Falling
                % back to where the grid was planned is the same rule
                % CONTACTCOORDS already applies to a localized array.
                return
            end
            x = fit.x; y = fit.y; z = fit.z;
        end

        function [x, y, z] = contactCoords(app, array)
            %CONTACTCOORDS  Where to draw an array: as found, or projected.
            %
            %   A subdural grid is recorded where the CT puts it, which is
            %   outside the pial surface by a millimetre or two - the dura,
            %   the fluid, and the brain having shifted under the opening.
            %   On a folded surface those millimetres are enough for a
            %   contact to sit down inside a sulcus and be hidden by the
            %   gyri beside it, which reads as the contacts having gone
            %   missing rather than as them being where they are.
            %
            %   The toolbox's own answer is the projection: the positions
            %   carried onto the smoothed cortical envelope, which is what
            %   IELEC.PROJECTARRAYS writes into array.projection. Drawn on
            %   the envelope they sit on the surface and can be seen.
            %
            %   Which of the two is on screen is a choice, never a silent
            %   substitution: a projected position is not where the contact
            %   was found.
            x = array.x; y = array.y; z = array.z;
            if ~app.checked('projected'), return, end
            if ~isfield(array, 'projection') || isempty(array.projection)
                return
            end
            q = array.projection{1};
            if ~isfield(q, 'x') || isempty(q.x) || numel(q.x) ~= numel(x)
                return
            end
            x = q.x; y = q.y; z = q.z;
        end

        function a = surfaceOpacity(app)
            %SURFACEOPACITY  How see-through the surfaces are, 0 to 1.
            %
            %   It starts at 0.5, where the old window's slider starts,
            %   and it has to be a control rather than a constant: an
            %   opaque surface hides every depth contact inside it, and a
            %   see-through one is harder to read the shape of. Neither is
            %   right for both jobs.
            %
            %   Opaque was tried as the default and put back. Half
            %   transparency on its own is not what made this window's
            %   contacts hard to read - the missing lines between them
            %   were, and 1.020 is half transparent too.
            a = app.SurfaceAlpha;
            if isfield(app.Controls, 'opacity') && isvalid(app.Controls.opacity)
                a = app.Controls.opacity.Value;
            end
            a = min(max(a, 0.05), 1);
        end

        function name = contactShape(app)
            name = 'Spheres';
            if isfield(app.Controls, 'model3d') && ...
                    isvalid(app.Controls.model3d)
                name = app.Controls.model3d.Value;
            end
        end

        function n = drawSlicePlanes(app, ax)
            %DRAWSLICEPLANES  The three 2-D views, where they actually are.
            %
            %   What 3D Slicer shows and the old window did not: the slices
            %   placed in space, so a contact can be seen against the
            %   anatomy it sits in rather than against a separate picture of
            %   it. The pixels are the same blend the 2-D views draw, so
            %   mixing, windowing and the CT edge reach this view too.
            %
            %   The slice is taken unturned here, because it is not being
            %   read on a screen - it is being laid on a surface whose four
            %   corners say which way round it goes. Rows run along the
            %   first in-plane axis, columns along the second, and the
            %   corners are built in that order; MESH2ANATSPACE puts them
            %   in millimetres, which is the space the brain is drawn in.
            n  = 0;
            bb = app.brainVoxelBox();

            for pl = 1:3
                v       = app.Voxel(pl);
                inPlane = setdiff(1:3, pl);
                a = inPlane(1);
                b = inPlane(2);

                % cropped to the brain, not the head. A slice taken across
                % the whole volume brings the face and the skull with it,
                % and a jaw in the 3-D view is not what anyone is looking
                % at - it also boxes the brain in behind three full-size
                % walls.
                idx     = cell(1,3);
                idx{pl} = v;
                idx{a}  = bb(1,a):bb(2,a);
                idx{b}  = bb(1,b):bb(2,b);
                img     = squeeze(app.Mixed(idx{:}, :));

                X = zeros(2); Y = zeros(2); Z = zeros(2);
                aEnds = bb(:,a)';
                bEnds = bb(:,b)';
                for i = 1:2
                    for j = 1:2
                        c     = zeros(1,3);
                        c(pl) = v;
                        c(a)  = aEnds(i);
                        c(b)  = bEnds(j);
                        m = mesh2AnatSpace(c, app.Project.S2);
                        X(i,j) = m(1); Y(i,j) = m(2); Z(i,j) = m(3);
                    end
                end

                surface(ax, X, Y, Z, 'CData', img, ...
                    'FaceColor', 'texturemap', 'EdgeColor', 'none', ...
                    'FaceLighting', 'none', 'PickableParts', 'none');
                n = n + 1;
            end
        end


        function bb = brainVoxelBox(app)
            %BRAINVOXELBOX  The voxels the brain surface spans, as [lo; hi].
            %
            %   From the surfaces the project carries rather than from what
            %   happens to be drawn, so that it does not depend on the order
            %   things are put in the view. The whole volume when there is
            %   no surface to go by.
            D  = size(app.Project.T1.img);
            D  = D(1:3);
            bb = [1 1 1; D];

            V = [];
            for f = {'verticesR', 'verticesL', ...
                     'vertices_SCE_R', 'vertices_SCE_L'}
                if isfield(app.Project, f{1}) && ~isempty(app.Project.(f{1}))
                    V = [V; app.Project.(f{1})]; %#ok<AGROW>
                end
            end
            if isempty(V), return, end

            m  = AnatSpace2Mesh(V, app.Project.S2);
            lo = max(floor(min(m, [], 1)), [1 1 1]);
            hi = min(ceil( max(m, [], 1)), D);
            if any(hi <= lo), return, end
            bb = [lo; hi];
        end

        function n = patchHemisphere(app, ax, side, withAtlas, which)
            %PATCHHEMISPHERE  One hemisphere, grey or coloured by the atlas.
            %
            %   WHICH is 'pial' for the folded surface or 'envelope' for the
            %   smooth cortical envelope the toolbox builds from it - the
            %   same pair the old window offers, under the names it uses in
            %   the file: verticesR and vertices_SCE_R.
            %
            %   The colours, when there are any, are the caches the file
            %   carried and IELEC.OPENPROJECT handed back - computing them
            %   again for a large parcellation is seconds. They are per
            %   pial vertex, so they only go on the pial surface.
            n = 0;
            if nargin < 5, which = 'pial'; end
            if strcmp(which, 'envelope')
                vName = ['vertices_SCE_' side];
                fName = ['faces_SCE_' side];
                withAtlas = false;
            else
                vName = ['vertices' side];
                fName = ['faces' side];
            end
            if ~isfield(app.Project, vName) || isempty(app.Project.(vName))
                return
            end

            h = patch(ax, 'Vertices', app.Project.(vName), ...
                          'Faces',    app.Project.(fName), ...
                          'LineStyle', 'none');

            cache = ['AnnotColor_' side];
            if withAtlas && isfield(app.Caches, cache) && ...
                    ~isempty(app.Caches.(cache))
                h.FaceVertexCData = app.Caches.(cache);
                h.FaceColor = 'interp';
            else
                h.FaceColor = [0.88 0.85 0.82];  % mvis.m's grey, warmed
            end
            h.FaceAlpha = app.surfaceOpacity();

            % Matte, not plastic. MATLAB's own presets leave a surface
            % either flat ('dull', almost no shape) or shiny ('shiny',
            % a highlight that reads as wet plastic). These are a high
            % roughness: most of the light diffuse, a trace of specular
            % with a tight exponent, and little ambient so that the gyri
            % keep their shadows. The lights do the rest.
            h.FaceLighting             = 'gouraud';
            h.BackFaceLighting         = 'reverselit';
            h.AmbientStrength          = 0.38;
            h.DiffuseStrength          = 0.85;
            h.SpecularStrength         = 0.12;
            h.SpecularExponent         = 20;
            h.SpecularColorReflectance = 0.0;

            % A click on the surface is how a slice is taken - see
            % SURFACECLICKED. The patch carries its own vertices, so the
            % callback has everything it needs without looking them up.
            h.ButtonDownFcn = @(src,~) app.surfaceClicked(src);
            n = 1;
        end


        function latticeFor(~, ax, pts, array, col)
            %LATTICEFOR  The lines between neighbouring contacts.
            %
            %   PLOTELECTRODESLINES has two branches. A grid it reshapes by
            %   rows and columns, so a layout that does not account for
            %   every contact makes it raise; that is worth refusing, and
            %   refusing it is the only thing this guard is for. A single
            %   row or column it joins in order and never looks at the
            %   layout at all, so a chain is drawn whatever the two numbers
            %   say - as the old window draws it.
            %
            %   An array can also reach here with no layout to speak of. A
            %   planning file is put into the project as it was read
            %   (IELEC.LOADTARGETS does not normalise), and
            %   CHECKELECTRODESTRUCTURE only fills rows in when the field
            %   is absent, so an empty one survives. Those are drawn as
            %   dots alone rather than stopping the whole redraw.
            if ~isfield(array, 'rows') || ~isfield(array, 'columns')
                return
            end
            r = array.rows; k = array.columns;
            if ~isnumeric(r) || ~isscalar(r) || ~isnumeric(k) || ~isscalar(k)
                return
            end
            if r < 1 || k < 1, return, end
            if min(r, k) ~= 1 && r * k ~= size(pts, 1), return, end
            plotElectrodesLines(pts, r, k, col, ax);
        end

        function reframe3D(app)
            %REFRAME3D  Put the camera back round the brain.
            %
            %   The toolbar's own restore button would give back the view
            %   the axes was born with, which is the view before anything
            %   was drawn. This gives the one DRAW3D would choose today.
            app.FrameNext = true;
            app.draw3D();
        end

        function framed = frameOnSurfaces(~, ax)
            %FRAMEONSURFACES  Put the camera round what is drawn as a surface.
            %
            %   The surfaces' own box, not a cube around it: a cube is as
            %   wide as the brain is long, and the view then has to fit
            %   that width, which leaves the brain small with air above and
            %   below it. The equal data aspect ratio is what keeps the
            %   shape honest; the limits only say what to look at.
            framed = false;
            h = findobj(ax, 'Type', 'patch');
            if isempty(h), return, end

            lo = [ inf  inf  inf];
            hi = [-inf -inf -inf];
            for k = 1:numel(h)
                V  = h(k).Vertices;
                lo = min(lo, min(V, [], 1));
                hi = max(hi, max(V, [], 1));
            end
            if any(~isfinite([lo hi])), return, end
            framed = true;

            middle = (lo + hi) / 2;
            half   = (hi - lo) / 2 * 1.04;       % a little air round it
            half   = max(half, 1);               % never a flat box
            ax.XLim = middle(1) + [-half(1) half(1)];
            ax.YLim = middle(2) + [-half(2) half(2)];
            ax.ZLim = middle(3) + [-half(3) half(3)];
            ax.DataAspectRatio = [1 1 1];

            % the fit leaves air on the long side; take some of it back,
            % but not so much that turning the brain pushes it out of frame
            camzoom(ax, 1.1);
        end

        function lightRig(~, ax)
            %LIGHTRIG  Three lights, the way a render is lit.
            %
            %   A single headlight - which is what camlight('headlight')
            %   gives, and what the old window used - puts the light where
            %   the eye is, so nothing casts a shadow towards the viewer
            %   and the shape flattens out. Three fixed lights instead: a
            %   warm key above and in front, a cool fill opposite it at a
            %   third of the strength, and a dim one from below to keep the
            %   underside from going black. A light's strength in MATLAB is
            %   its colour, which is why the fill is a dark grey-blue
            %   rather than white.
            %
            %   They are infinite and fixed in the data, not on the camera,
            %   so turning the brain moves the light across it.
            delete(findobj(ax, 'Type', 'light'));
            light(ax, 'Style', 'infinite', 'Position', [ 1.0  1.0  0.8], ...
                  'Color', [1.00 0.96 0.90]);
            light(ax, 'Style', 'infinite', 'Position', [-1.0 -0.6  0.3], ...
                  'Color', [0.34 0.38 0.46]);
            light(ax, 'Style', 'infinite', 'Position', [-0.3  0.4 -1.0], ...
                  'Color', [0.26 0.25 0.24]);
        end

        function yes = checked(app, name)
            yes = isfield(app.Controls, name) && ...
                  isvalid(app.Controls.(name)) && ...
                  logical(app.Controls.(name).Value);
        end

        function redrawAll(app)
            app.redrawPlanes();
            app.draw3D();
            app.showCounts();
        end

        function clusterPressed(app)
            %CLUSTERPRESSED  Split the selected voxels into contacts.
            if ~app.hasProject(), return, end
            n = app.Controls.nContacts.Value;
            try
                [app.Project, app.Work, quality] = ielec.cluster( ...
                    struct('nClusters', n), app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end

            % what the layer hands back about the fit, for the user to judge
            said = sprintf('%d contacts in progress', ...
                size(app.Work.GS, 1));
            if isstruct(quality) && isfield(quality, 'meanDistance')
                said = sprintf('%s, %.1f mm apart on average', said, ...
                    quality.meanDistance);
            end
            app.showMessage([said '.']);
            app.redrawAll();
        end

        function showAnatomySpace(app)
            %SHOWANATOMYSPACE  Show which space the project is in.
            %
            %   Not a choice. A contact is stored in one space, and
            %   IELEC.LABEL does not transform anything - it reads x, y
            %   and z as they are and asks the atlas of the space it is
            %   told. Told the wrong one it answers confidently and
            %   wrongly, which is why the old window never offered this as
            %   a switch: it derived it from the project every time
            %   (electrodes_gui.m:891, :1028, :3950). The buttons show
            %   which space this project is in, and are disabled.
            if ~isfield(app.Controls, 'anatomySpace'), return, end
            here = fieldOrText(app.Project, 'currentSpace');
            spaces = app.Controls.anatomySpace;
            for i = 1:numel(spaces)
                if ~isvalid(spaces(i)), continue, end
                spaces(i).Value  = strcmp(spaces(i).Text, here);
                spaces(i).Enable = 'off';
            end
        end

        function pickOne(app, src, name)
            %PICKONE  Make a row of state buttons one choice.
            %
            %   A segment is built as several state buttons, which are
            %   several switches until something says they are one answer.
            if ~isfield(app.Controls, name), return, end
            group = app.Controls.(name);
            for i = 1:numel(group)
                group(i).Value = group(i) == src;
            end
        end

        function name = chosenIn(app, control, fallback)
            %CHOSENIN  Which button of a segment is down.
            name = fallback;
            if ~isfield(app.Controls, control), return, end
            group = app.Controls.(control);
            for i = 1:numel(group)
                if isvalid(group(i)) && group(i).Value
                    name = group(i).Text;
                    return
                end
            end
        end

        function localizeModePressed(app, src)
            %LOCALIZEMODEPRESSED  Change which route the Localize step shows.
            %
            %   The two routes are sections, and SHOWSTEP is what builds
            %   them, so moving the switch rebuilds the step - which
            %   deletes the button that is calling this. That is safe, and
            %   it is what keeps one set of controls rather than two: the
            %   kind and the size live in APP.ARRAYKIND and APP.LATTICE,
            %   so they come back on the other side of the switch as they
            %   were left.
            if strcmp(app.LocalizeMode, src.Text)
                % the one already down, pressed again: a segment is one
                % answer, so it stays down rather than toggling off
                src.Value = true;
                return
            end
            app.LocalizeMode = src.Text;
            app.showStep('Localize');
        end

        function pickArrayKind(app, src)
            %PICKARRAYKIND  One of the three, never none and never two.
            app.ArrayKind = src.Text;
            app.pickOne(src, 'arrayType');
            app.showLatticeBoxes();
        end

        function latticeChanged(app)
            %LATTICECHANGED  Keep the lattice where the step can find it.
            %
            %   The boxes come and go with the step and with the switch
            %   above it; the numbers they hold do not. Called from the
            %   boxes, and again by the two buttons that read them, so
            %   that a number typed and not committed before the button
            %   was pressed is still the number used.
            if ~isfield(app.Controls, 'lattice'), return, end
            box = app.Controls.lattice;
            for i = 1:min(numel(box), numel(app.Lattice))
                if isvalid(box(i))
                    app.Lattice(i) = box(i).Value;
                end
            end
        end

        function showLatticeBoxes(app)
            %SHOWLATTICEBOXES  Grey the boxes this route will not read.
            %
            %   Rows is a grid's question in both routes, but for two
            %   different reasons. IELEC.FITARRAY refuses cfg.rows other
            %   than 1 for a strip or a depth. IELEC.INDEXARRAY forces
            %   nothing: it reads rows and columns only for cfg.shape
            %   'grid', where it requires their product to be the number
            %   of contacts, and for 'depth' it never reads them at all.
            %   It is INDEXPRESSED that sends rows 1 for a strip.
            %
            %   Columns is a question for the fit whatever the kind -
            %   IELEC.FITARRAY calls it contacts per row and wants it for
            %   a depth as much as for a grid - and not a question for the
            %   indexing, which has the contacts already: INDEXPRESSED
            %   sends columns for a grid, counts them itself for a strip,
            %   and does not send it at all for a depth. A box that is
            %   read for one kind and overwritten for the other two should
            %   not look the same in all three.
            if ~isfield(app.Controls, 'lattice'), return, end
            box = app.Controls.lattice;
            if ~all(isvalid(box)), return, end
            isGrid = strcmp(app.arrayKind(), 'Grid');
            box(1).Enable = matlab.lang.OnOffSwitchState(isGrid);
            if numel(box) >= 2
                box(2).Enable = matlab.lang.OnOffSwitchState(isGrid || ...
                    ~strcmp(app.LocalizeMode, 'Clustering'));
            end
        end

        function name = arrayKind(app)
            %ARRAYKIND  Which of Grid, Strip and Depth is chosen.
            %
            %   The property, not the buttons: they are rebuilt with the
            %   step and with the switch above it.
            name = app.ArrayKind;
        end

        function showCounts(app)
            %SHOWCOUNTS  How many contacts are in progress, how many anchors.
            %
            %   The counter the design notes ask for in both routes -
            %   "Counter with the number of electrodes" in the clustering
            %   one, "Counter with the number of anchors (same function)"
            %   in the modeling one - and one function for the two, as the
            %   notes say. Only the route on show has its label, so each
            %   is written only where there is something to write on.
            %
            %   Both lists are work's and neither is in an array yet:
            %   contacts in progress are work.GS, which Index consumes,
            %   and anchors are work.anchors, which a fit held to them
            %   would consume. That is why they are counted here and not
            %   in the Arrays table.
            app.writeCount('contactCount', ...
                size(fieldOrNumeric(app.Work, 'GS'), 1), ...
                'contact', 'in progress');
            app.writeCount('anchorCount', ...
                size(fieldOrNumeric(app.Work, 'anchors'), 1), ...
                'anchor', 'set');
        end

        function writeCount(app, name, n, word, tail)
            %WRITECOUNT  One counter's line: how many, then of what.
            if ~isfield(app.Controls, name), return, end
            c = app.Controls.(name);
            if ~all(isvalid(c)), return, end
            if n == 0
                c.Text = sprintf('No %ss %s', word, tail);
            elseif n == 1
                c.Text = sprintf('1 %s %s', word, tail);
            else
                c.Text = sprintf('%d %ss %s', n, word, tail);
            end
        end

        function n = contactsToNumber(app, cfg)
            %CONTACTSTONUMBER  How many contacts the Index button is about.
            %
            %   The ones in progress when there are any, and otherwise the
            %   ones of the array being numbered again - the same two cases
            %   INDEXPRESSED tells apart.
            gs = fieldOrNumeric(app.Work, 'GS');
            if ~isempty(gs)
                n = size(gs, 1);
                return
            end
            n = 0;
            arrays = fieldOrEmpty(app.Project, 'electrodes');
            if isfield(cfg, 'index') && cfg.index >= 1 && ...
                    cfg.index <= numel(arrays)
                n = numel(arrays{cfg.index}.x);
            end
        end

        function indexPressed(app)
            %INDEXPRESSED  Number the contacts, and put the array in.
            %
            %   The old window's Index button is two buttons in one, told
            %   apart by whether there are contacts in progress: with them,
            %   they are numbered and become a new array; without them, the
            %   array on show is numbered again from its own coordinates,
            %   which is how a grid that came out in the wrong order is put
            %   right. IELEC.INDEXARRAY takes both through cfg.index.
            if ~app.hasProject(), return, end

            app.latticeChanged();   % whatever the boxes hold now
            cfg   = [];
            fresh = ~isempty(fieldOrNumeric(app.Work, 'GS'));
            if ~fresh
                % which array is on show is kept where the layer keeps it,
                % and where FILLCONTACTTABLE reads it from
                cfg.index = 0;
                if isfield(app.Work, 'selection') && ...
                        isfield(app.Work.selection, 'array')
                    cfg.index = app.Work.selection.array;
                end
            end

            switch app.arrayKind()
                case 'Grid'
                    cfg.shape   = 'grid';
                    cfg.rows    = app.Lattice(1);
                    cfg.columns = app.Lattice(2);

                case 'Strip'
                    % A STRIP IS A GRID OF ONE ROW, and it has to be asked
                    % for that way. Sent as a depth electrode it comes back
                    % Type 'depth' - INDEXDEPTHELECTRODES sets that and
                    % nothing else can - and a strip stored as a depth
                    % array is then skipped, silently, by the brain-shift
                    % projection, which carries grids and strips and
                    % nothing else (arrayProjectionState.m:38). Asked for
                    % as a grid of one row, INDEXGRIDELECTRODES sees the
                    % one row and records Type 'strip'.
                    %
                    % This is how the old window represents a strip too:
                    % electrodes_gui.m:3102-3112 presses the Grid button
                    % and sets rows to 1.
                    cfg.shape   = 'grid';
                    cfg.rows    = 1;
                    cfg.columns = app.contactsToNumber(cfg);

                otherwise
                    cfg.shape = 'depth';
            end

            try
                [app.Project, app.Work, array] = ielec.indexArray( ...
                    cfg, app.Project, app.Work);
                acceptCfg = [];
                if ~fresh, acceptCfg.index = cfg.index; end
                [app.Project, app.Work, where] = ielec.acceptArray( ...
                    acceptCfg, app.Project, app.Work, array);
            catch err
                app.showMessage(err.message);
                return
            end

            app.selectArray(where);
            if fresh
                app.showMessage(sprintf( ...
                    '%d contacts numbered and added as array %d.', ...
                    numel(array.x), where));
            else
                app.showMessage(sprintf('Array %d numbered again.', where));
            end
            app.redrawAll();
            app.fillContactTable();
        end

        function addHere(app, group, word)
            %ADDHERE  Put a contact or an anchor where the cursor is.
            if ~app.hasProject(), return, end
            mm = mesh2AnatSpace(app.Voxel, app.Project.S2);
            try
                [app.Project, app.Work] = ielec.addCoordinate( ...
                    struct('coordinate', mm, 'group', group), ...
                    app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end
            app.showMessage(sprintf('%s added at x %.1f  y %.1f  z %.1f.', ...
                [upper(word(1)) word(2:end)], mm));
            app.redrawAll();
        end

        function removeHere(app, only)
            %REMOVEHERE  Take out the contact or anchor nearest the cursor.
            %
            %   ONLY 'anchors' looks at the anchors and at nothing else,
            %   which is what the modeling route's Delete means. Left out,
            %   it is the clustering route's Delete, described below.
            if nargin < 2, only = ''; end
            if ~app.hasProject(), return, end
            mm = mesh2AnatSpace(app.Voxel, app.Project.S2);

            % Contacts first, anchors after: the old window's Delete took
            % a contact and could not make an anchor at all, so taking a
            % contact when there is one under the cursor is what it did.
            % But the Add anchor button makes them now, and a point that
            % can be put down and not picked up is a trap - work.anchors
            % reaches the .iel, and an anchor left in one silently holds
            % the next fit to itself.
            try
                if strcmp(only, 'anchors')
                    [app.Project, app.Work, gone] = ielec.removeCoordinate( ...
                        struct('coordinate', mm, 'group', 'anchors'), ...
                        app.Project, app.Work);
                    word = 'Anchor';
                else
                    [app.Project, app.Work, gone] = ielec.removeCoordinate( ...
                        struct('coordinate', mm), app.Project, app.Work);
                    word = 'Contact';
                    if ~gone
                        [app.Project, app.Work, gone] = ...
                            ielec.removeCoordinate(struct('coordinate', mm, ...
                            'group', 'anchors'), app.Project, app.Work);
                        word = 'Anchor';
                    end
                end
            catch err
                app.showMessage(err.message);
                return
            end
            if gone
                app.showMessage([word ' removed.']);
            elseif strcmp(only, 'anchors')
                % the layer reports rather than raises, so say so plainly
                app.showMessage('No anchor within 2 mm of the cursor.');
            else
                app.showMessage('No contact or anchor within 2 mm of the cursor.');
            end
            app.redrawAll();
        end

        function clearHere(app)
            if ~app.hasProject(), return, end
            try
                [app.Project, app.Work] = ielec.clearCoordinates( ...
                    [], app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end
            left = size(fieldOrNumeric(app.Work, 'anchors'), 1);
            if left > 0
                % anchors are a separate list and clearCoordinates empties
                % one at a time. Leaving them is the old behaviour; saying
                % so is what stops them being forgotten.
                app.showMessage(sprintf( ...
                    ['Contacts cleared - Undo brings them back. ' ...
                     '%d anchor(s) still set; Delete takes one back.'], left));
            else
                app.showMessage('Cleared. Undo brings them back.');
            end
            app.redrawAll();
        end

        function undoHere(app)
            if ~app.hasProject(), return, end
            try
                [app.Project, app.Work] = ielec.undoCoordinates( ...
                    [], app.Project, app.Work);
            catch err
                app.showMessage(err.message);
                return
            end
            % Undo is a swap: pressing it again puts them back as they were
            said = sprintf('Undone - %d contacts in progress', ...
                size(fieldOrNumeric(app.Work, 'GS'), 1));
            nAnchor = size(fieldOrNumeric(app.Work, 'anchors'), 1);
            if nAnchor > 0
                said = sprintf('%s, %d anchor(s)', said, nAnchor);
            end
            app.showMessage([said '.']);
            app.redrawAll();
        end

        function fitPressed(app)
            %FITPRESSED  Fit the model to the selected voxels.
            %
            %   The size and spacing come from the three boxes above the
            %   button, and the kind from the Type beside them - the same
            %   three the Index button reads, kept in APP.LATTICE and
            %   APP.ARRAYKIND so that the switch at the top of the step
            %   does not throw them away. IELEC.FITARRAY proposes the
            %   array and IELEC.ACCEPTARRAY puts it in, as they are paired
            %   for Index and as the old window pairs them.
            %
            %   THE ANCHORS ARE NOT USED YET. IELEC.FITARRAY holds a fit to
            %   them only when it is told which contact of the array each
            %   one is - cfg.nailNumbers - and the table the old window
            %   asks that in has no counterpart here yet. Leaving
            %   cfg.useNailedContacts at false leaves the anchors where
            %   they are rather than consuming them into a fit that was
            %   not actually held to them, and the message says so, so
            %   that an anchor nobody used is not mistaken for one that
            %   was.
            %
            %   TWO OF THE OLD DIALOG'S QUESTIONS ARE NOT ASKED HERE, and
            %   both take their default rather than erroring: cfg.overlap,
            %   which the old window asks for a grid and a strip
            %   (electrodes_gui.m:3089, :3104) and which defaults to 0,
            %   and cfg.firstSecondSpacing, the first-to-second gap of a
            %   Behnke-Fried depth (:3119), which defaults to [] and so to
            %   the same as cfg.spacing. An overlapping grid and a
            %   Behnke-Fried electrode therefore fit as if they were
            %   ordinary ones. Neither has a box in this panel yet.
            if ~app.hasProject(), return, end

            app.latticeChanged();   % whatever the boxes hold now
            % IELEC.ACCEPTARRAY clears the contacts in progress, which is
            % how the Index button's own pairing works and which the Fit
            % button has always inherited. On this route they are not on
            % screen and have no count beside them, so the message is the
            % only place it can be said.
            nInProgress = size(fieldOrNumeric(app.Work, 'GS'), 1);
            kind = lower(app.arrayKind());
            cfg = [];
            cfg.type    = kind;
            cfg.rows    = app.Lattice(1);
            cfg.columns = app.Lattice(2);
            cfg.spacing = app.Lattice(3);
            if ~strcmp(kind, 'grid')
                % a strip and a depth are one row, which is what
                % IELEC.FITARRAY's help asks for
                cfg.rows = 1;
            end

            try
                [app.Project, app.Work, array] = ielec.fitArray( ...
                    cfg, app.Project, app.Work);
                [app.Project, app.Work, where] = ielec.acceptArray( ...
                    [], app.Project, app.Work, array);
            catch err
                app.showMessage(err.message);
                return
            end

            app.selectArray(where);
            said = sprintf('%s of %d contacts fitted and added as array %d.', ...
                [upper(kind(1)) kind(2:end)], numel(array.x), where);
            nAnchor = size(fieldOrNumeric(app.Work, 'anchors'), 1);
            if nAnchor > 0
                said = sprintf(['%s %d anchor(s) were not used - the fit ' ...
                    'is held to an anchor only when it is told which ' ...
                    'contact the anchor is, and that is not wired yet.'], ...
                    said, nAnchor);
            end
            if nInProgress > 0
                said = sprintf(['%s %d contact(s) in progress were cleared ' ...
                    'by accepting it - Undo brings them back.'], ...
                    said, nInProgress);
            end
            app.showMessage(said);
            app.redrawAll();
            app.fillContactTable();
        end

        function toFront(app)
            %TOFRONT  Put the window back in front.
            %
            %   UIGETFILE and UIPUTFILE are native modal dialogs, and when
            %   one closes the window it belongs to does not necessarily
            %   come back with it - opening a project sent this one behind
            %   whatever was behind it, and it had to be found again.
            if isvalid(app.UIFigure)
                figure(app.UIFigure);
            end
        end

        function yes = hasProject(app)
            yes = ~isempty(app.Mixed);
            if ~yes
                app.showMessage('Open a project first.');
            end
        end

        function remix(app)
            %REMIX  Blend the volumes again and redraw - the slider moved.
            if isempty(app.Mixed), return, end
            if isfield(app.Controls, 'mixing')
                app.MixValue = app.Controls.mixing.Value;
            end
            app.Mixed = app.blendVolumes();
            app.redrawPlanes();
        end

        function showMessage(app, line)
            %SHOWMESSAGE  Say something in the Messages box, and show it.
            %
            %   The box is a short footer panel and the log only grows, so
            %   without the scroll a new line lands below the fold. That
            %   matters most for the one message nobody would otherwise
            %   see: the warning that a slow call is about to start.
            app.MessageBox.Value = [app.MessageBox.Value; {line}];
            scroll(app.MessageBox, 'bottom');
        end

        % ----------------------------------------------------------
        function buildTopBar(app)
            app.TopBar = uigridlayout(app.Root, [1 4]);
            app.TopBar.Layout.Row  = 1;
            app.TopBar.ColumnWidth = {'fit', '1x', 'fit', 'fit'};
            app.TopBar.RowHeight   = {'1x'};
            app.TopBar.Padding     = [0 0 0 0];
            app.TopBar.ColumnSpacing = 14;

            % Toggle buttons rather than a uitabgroup, because a tab group
            % would take the views with it and the whole point is that
            % they stay. The window's name is not among them any more: the
            % title bar says it already, and the room is wanted for the
            % two tabs that came in from the menu bar.
            near  = app.TABS(1:end-1);
            steps = uigridlayout(app.TopBar, [1 numel(near)]);
            steps.Layout.Column = 1;
            steps.ColumnWidth = repmat({86}, 1, numel(near));
            steps.RowHeight   = {28};
            steps.Padding     = [0 0 0 0];
            steps.ColumnSpacing = 4;
            for k = 1:numel(near)
                app.addTab(steps, near{k}, k);
            end

            app.FileLabel = uilabel(app.TopBar, 'Text', '(no project open)');
            app.FileLabel.Layout.Column = 2;
            app.FileLabel.HorizontalAlignment = 'right';

            % and the last tab on its own at the far end, away from the
            % six, because nothing in it belongs to the work
            far = uigridlayout(app.TopBar, [1 1]);
            far.Layout.Column = 3;
            far.ColumnWidth   = {96};
            far.RowHeight     = {28};
            far.Padding       = [0 0 0 0];
            app.addTab(far, app.TABS{end}, 1);

            app.ThemeSwitch = uiswitch(app.TopBar, 'slider', ...
                'Items', {'light', 'dark'});
            app.ThemeSwitch.Layout.Column = 4;
            app.ThemeSwitch.Value = 'light';
            if app.Theme.isDark, app.ThemeSwitch.Value = 'dark'; end
            app.ThemeSwitch.ValueChangedFcn = @(src,~) app.switchTheme(src.Value);
        end

        function addTab(app, parent, name, column)
            %ADDTAB  One of the strip's toggle buttons.
            %
            %   The tooltip says which step of the work it is, for the
            %   five that are one. Project and iElectrodes say what they
            %   are instead, because numbering them would put them in a
            %   sequence they are not part of.
            b = uibutton(parent, 'state', 'Text', name);
            b.Layout.Column = column;
            k = find(strcmp(app.STEPS, name));
            if isempty(k)
                switch name
                    case 'Project'
                        b.Tooltip = 'The project, and the files in it';
                    case 'iElectrodes'
                        b.Tooltip = 'Layout, colours, options and help';
                    otherwise
                        % a tab added to TABS and nowhere else would
                        % otherwise borrow whichever words came last
                        error('iElectrodes2:badTab', ...
                            'iElectrodes2: no tooltip for the tab ''%s''.', name);
                end
            else
                b.Tooltip = sprintf('Step %d of %d', k, numel(app.STEPS));
            end
            b.ValueChangedFcn = @(src,~) app.stepClicked(name, src);
            app.StepButtons.(name) = b;
        end

        function stepClicked(app, name, src)
            src.Value = true;          % a step cannot be switched off
            app.showStep(name);
        end

        % ----------------------------------------------------------
        function buildLeft(app)
            app.LeftCol = uigridlayout(app.Body, [2 1]);
            app.LeftCol.Layout.Column = 1;
            app.LeftCol.RowHeight   = {'1x', app.FOOTHEIGHT};
            app.LeftCol.ColumnWidth = {'1x'};
            app.LeftCol.Padding     = [0 0 0 0];
            app.LeftCol.RowSpacing  = 10;

            % three planes above, the voxels and the 3-D below - the
            % mock-up's arrangement, and the reason the top row is three is
            % that a plane is read against the other two
            app.ViewGrid = uigridlayout(app.LeftCol, [2 6]);
            app.ViewGrid.Layout.Row = 1;
            app.ViewGrid.RowHeight   = {'1x', '1x'};
            app.ViewGrid.ColumnWidth = repmat({'1x'}, 1, 6);
            app.ViewGrid.Padding     = [0 0 0 0];
            app.ViewGrid.RowSpacing    = 10;
            app.ViewGrid.ColumnSpacing = 10;

            spec = {
                'zPlane',    'Axial (Z)',          1, [1 2], '-- of --'
                'yPlane',    'Coronal (Y)',        1, [3 4], '-- of --'
                'xPlane',    'Sagittal (X)',       1, [5 6], '-- of --'
                'voxels',    'CT voxels above threshold', 2, [1 3], 'no CT loaded'
                'threeD',    'Surfaces and contacts', 2, [4 6], 'nothing to show'
                };
            for k = 1:size(spec, 1)
                p = uipanel(app.ViewGrid, 'Title', spec{k,2});
                p.Layout.Row    = spec{k,3};
                p.Layout.Column = spec{k,4};
                g = uigridlayout(p, [2 1]);
                g.RowHeight   = {'1x', 16};
                g.ColumnWidth = {'1x'};
                g.Padding     = [3 3 3 3];
                g.RowSpacing  = 2;
                ax = uiaxes(g);
                ax.Layout.Row = 1;
                ax.XTick = []; ax.YTick = [];

                % The two views in space are turned, the three planes are
                % clicked. A plane that rotates under the pointer is a
                % plane that cannot be clicked accurately, so they keep
                % their toolbars off; the views in space need theirs, or
                % the only way to turn the brain is to guess that dragging
                % works.
                if ismember(spec{k,1}, {'voxels', 'threeD'})
                    tb = axtoolbar(ax, {'rotate', 'pan', 'zoomin', 'zoomout'});
                    if strcmp(spec{k,1}, 'threeD')
                        home = axtoolbarbtn(tb, 'push');
                        home.Icon    = 'restoreview';
                        home.Tooltip = 'Frame on the brain again';
                        home.ButtonPushedFcn = @(~,~) app.reframe3D();
                    end
                else
                    ax.Toolbar.Visible = 'off';
                    disableDefaultInteractivity(ax);
                end
                cap = uilabel(g, 'Text', spec{k,5});
                cap.Layout.Row = 2;
                cap.FontSize = 10;
                cap.HorizontalAlignment = 'right';
                app.Views.(spec{k,1}) = struct('panel', p, 'axes', ax, ...
                                               'caption', cap);
            end

            % "Info box: Current coordinates and current anatomical
            % label. Place it next to the Messages box. Always visible." -
            % the design notes, which is why it is a row of the window
            % rather than one of a step's sections, so that it is there
            % whichever tab is up. It still folds: PANELWITHHEADER's own
            % help reads "always visible" as always being THERE, and
            % CURSORLABEL is asked for a label even while it is folded -
            % which costs a cube of the parcellation and a reload of the
            % LUT per cursor move for text nobody can see. Written down
            % in docs/TODO.md rather than guarded here, because the fold
            % would then have to ask for the label back.
            bottom = uigridlayout(app.LeftCol, [1 2]);
            bottom.Layout.Row    = 2;
            bottom.ColumnWidth   = {260, '1x'};
            bottom.RowHeight     = {'1x'};
            bottom.Padding       = [0 0 0 0];
            bottom.ColumnSpacing = 10;

            [info, ig] = app.panelWithHeader(bottom, 'cursor', 'Cursor');
            info.Layout.Column = 1;
            % Until a project is open there is no cursor and nothing to
            % label - REDRAWPLANES returns on an empty APP.MIXED without
            % reaching the box - so this says that rather than naming a
            % label it has not got.
            app.InfoLabel = uilabel(ig, 'Text', ...
                {'x --    y --    z --'; 'No project open'});
            app.InfoLabel.VerticalAlignment = 'top';
            app.setSizer('cursor', @(~) app.sizeFootRow());

            [msg, mg] = app.panelWithHeader(bottom, 'messages', 'Messages');
            msg.Layout.Column = 2;
            app.MessageBox = uitextarea(mg, 'Editable', 'off', 'Value', ...
                {'iElectrodes 2 - open a project from the Project tab.'});
            app.setSizer('messages', @(~) app.sizeFootRow());
        end

        % ----------------------------------------------------------
        function buildRight(app)
            app.RightCol = uigridlayout(app.Body, [3 1]);
            app.RightCol.Layout.Column = 2;
            % The step's own controls first, the view switches under
            % them, and the contacts last. The step is the work and the
            % table is a reading of it, and a reading belongs under the
            % thing it reads rather than above it, where it pushed the
            % controls down the column.
            app.RightCol.RowHeight   = {'1x', 'fit', app.TABLEHEIGHT};
            app.RightCol.ColumnWidth = {'1x'};
            app.RightCol.Padding     = [0 0 0 0];
            app.RightCol.RowSpacing  = 10;

            app.StepStack = uigridlayout(app.RightCol, [1 1]);
            app.StepStack.Layout.Row  = 1;
            app.StepStack.ColumnWidth = {'1x'};
            app.StepStack.Padding     = [0 0 0 0];
            app.StepStack.RowSpacing  = 8;
            app.StepStack.Scrollable  = 'on';

            app.ViewBlock = uigridlayout(app.RightCol, [3 1]);
            app.ViewBlock.Layout.Row  = 2;
            app.ViewBlock.ColumnWidth = {'1x'};
            app.ViewBlock.RowHeight   = {'fit', 'fit', 'fit'};
            app.ViewBlock.Padding     = [0 0 0 0];
            app.ViewBlock.RowSpacing  = 8;
            app.buildViewBlock();

            % the contacts stay whatever step is current, because every
            % step is about them - at the foot of the column, not its head
            [cp, cg] = app.panelWithHeader(app.RightCol, 'contacts', 'Contacts');
            cp.Layout.Row = 3;
            app.ContactTable = uitable(cg, 'Data', cell(0,4), ...
                'ColumnName', {'Label', 'x', 'y', 'z'});
            app.ContactTable.ColumnWidth = {'1x', '1x', '1x', '1x'};
            app.setSizer('contacts', @(open) app.sizeContactsPanel(open));
        end

        function sizeContactsPanel(app, open)
            % row 3 now: the contacts sit at the foot of the column
            if open
                app.RightCol.RowHeight{3} = app.TABLEHEIGHT;
            else
                app.RightCol.RowHeight{3} = 46;
            end
        end

        % ----------------------------------------------------------
        function buildViewBlock(app)
            % "Visualization and Navigation" in the design notes. It is a
            % peer of Localization there, not one of the five steps,
            % because it applies whatever step is current - so it sits
            % under the step's own controls, reachable from all of them and
            % in the way of none. Collapsed to start, which is what the
            % notes ask for by calling the 2D and 3D blocks collapsible.
            app.addSection(0, 'view2d', '2D view', {
                'Show atlas',                 'check',  'showAtlas'
                'MRI / CT blend',             'slider', 'mixing'
                'Show CT edge',               'check',  'ctEdge'
                'Show crosshair',             'check',  'crosshair'
                'Radiological convention',    'check',  'radiological'}, ...
                app.ViewBlock);

            app.addSection(0, 'view3d', '3D view', {
                'Take a slice by clicking',   'check', 'pickSlice'
                'Show the slices in space',   'check', 'slicePlanes'
                'Pial surfaces (L/R)',        'check',  'pial'
                'Surface opacity',            'slider', 'opacity'
                'Atlas on the surface',       'check', 'atlasSurface'
                'Smoothed surface (L/R)',     'check', 'envelope3d'
                'Projected to the envelope',  'check', 'projected'
                'Planned targets',            'check', 'planned'
                'Contact labels',             'check', 'contactLabels'
                'Contacts drawn as',          'model', 'model3d'}, app.ViewBlock);

            app.addSection(0, 'navigate', 'Navigation', {
                'Arrays',                     'arrays', ''
                'All contacts, not just this slice', 'check', 'collapse'}, ...
                app.ViewBlock);

            % WHAT THE 3-D VIEW STARTS AS
            %
            % Where the old window starts, read out of electrodes_gui.fig
            % rather than chosen here: both hemispheres shown, the
            % annotation on, the surfaces half see-through, the envelope
            % off, projections off, the planning overlay on. A new window
            % that opens a familiar project onto an unfamiliar picture is a
            % change nobody asked for.
            %
            % What is different is how it is drawn, not what is shown:
            % spheres rather than flat markers, no axes box, three fixed
            % lights rather than a headlight, and a camera framed on the
            % surfaces - from the view the old window opens at, which this
            % one opens at too.
            app.Controls.pial.Value         = true;
            app.Controls.planned.Value      = true;
            app.Controls.model3d.Value      = 'Spheres';
            app.Controls.opacity.Value      = app.SurfaceAlpha;

            app.Controls.atlasSurface.Value = true;

            % Off to start. The three planes span the whole volume, so
            % with all of them on they box the brain in and it is the
            % planes you see - which is true of 3D Slicer too, where
            % turning slices on and off is half of using the 3-D view.
            % The surfaces are what this view is for; the slices are a
            % tick away when a contact has to be seen against anatomy.
            app.Controls.slicePlanes.Value = false;

            for n = {'slicePlanes', 'pial', 'atlasSurface', ...
                     'contactLabels', 'envelope3d', 'pickSlice'}
                app.Controls.(n{1}).ValueChangedFcn = @(~,~) app.draw3D();
            end
            % these two change what is on the planes as well as in space
            app.Controls.projected.ValueChangedFcn = @(~,~) app.redrawAll();
            app.Controls.planned.ValueChangedFcn   = @(~,~) app.redrawAll();
            app.Controls.model3d.ValueChangedFcn = @(~,~) app.draw3D();
            app.Controls.opacity.ValueChangedFcn = @(~,~) app.draw3D();

            % Where the old window starts, read out of electrodes_gui.fig
            % rather than chosen here: the parcellation box is ticked, so is
            % the collapse box, and the MRI-CT slider sits at 0.5. A new
            % window that opens a project onto a different picture than the
            % one people know is a change nobody asked for.
            app.Controls.crosshair.Value = true;
            app.Controls.showAtlas.Value = true;
            app.Controls.collapse.Value  = true;
            app.Controls.mixing.Value    = 0.5;
            app.MixValue                 = 0.5;

            for n = {'showAtlas', 'crosshair', 'collapse'}
                app.Controls.(n{1}).ValueChangedFcn = @(~,~) app.redrawPlanes();
            end
            % these two change the blend itself, so the volume is mixed again
            for n = {'mixing', 'ctEdge'}
                app.Controls.(n{1}).ValueChangedFcn = @(~,~) app.remix();
            end

            % "Radiological convention" is left alone on purpose. Which way
            % round the planes are drawn is the one thing in this window
            % that can be wrong without looking wrong, and the old window
            % has no such switch to copy - it draws one way. Guessing which
            % side of it the toolbox is on is not a thing to guess.
            app.Controls.radiological.Enable = 'off';

            for n = {'view2d', 'view3d', 'navigate'}
                app.toggleSection(n{1});       % start collapsed
            end
        end

        % ----------------------------------------------------------
        function showStep(app, name)
            app.Step = name;
            for k = 1:numel(app.TABS)
                s = app.TABS{k};
                app.StepButtons.(s).Value = strcmp(s, name);
            end

            delete(allchild(app.StepStack));
            % only the step's own sections go; the view block's survive,
            % because they belong to no step
            keep = struct();
            f = fieldnames(app.Sections);
            for i = 1:numel(f)
                if isvalid(app.Sections.(f{i}).panel)
                    keep.(f{i}) = app.Sections.(f{i});
                end
            end
            app.Sections = keep;

            % the same for the named controls: a step's own go with it
            f = fieldnames(app.Controls);
            for i = 1:numel(f)
                if ~all(isvalid(app.Controls.(f{i})))
                    app.Controls = rmfield(app.Controls, f{i});
                end
            end

            % what each step asks for, from the design notes
            switch name
                case 'Project'
                    % The old Project menu, as a panel. What each row
                    % calls: IELEC.NEWPROJECT, IELEC.OPENPROJECT,
                    % IELEC.SAVEPROJECT, IELEC.LOADCT, IELEC.LOADMASK,
                    % IELEC.DUMMYMASK, IELEC.TRIMIMAGES,
                    % IELEC.LOADANATOMY, IELEC.LOADSURFACES twice - once
                    % for the pial surfaces and once, with target
                    % 'envelope', for the smooth cortical envelope - and
                    % IELEC.LOADANNOTATIONS.
                    %
                    % What the project has is not repeated here: the
                    % design notes put that on the bottom bar, where
                    % STATUSLINE already prints it.
                    spec = {
                        'projectfile', 'This project', {
                            'New project',                 'button', 'newProject'
                            'Open project / Save project', 'pair',   'openSave'}
                        'images',      'Images', {
                            'Load CT',                     'file',   'fileCT'
                            'Load brain mask',             'file',   'fileMask'
                            'Use a mask of ones',          'button', 'dummyMask'
                            'Trim the images',             'button', 'trimNow'}
                        'anatfiles',   'Anatomy files', {
                            'Load atlas',                  'file',   'fileAtlas'
                            'Load surfaces',               'file',   'filePial'
                            'Load envelope',               'file',   'fileEnvelope'
                            'Load annotations',            'file',   'fileAnnot'
                            'Centre the surfaces',         'check',  'centreSurfaces'}
                        };
                case 'iElectrodes'
                    % What the Settings and Help menus held. Only About
                    % answers for itself so far; the other four were
                    % disabled as menu items and are disabled here, which
                    % is at least honest about what the window can do.
                    spec = {
                        'look',  'Layout, colours and fonts', {
                            'Layout...',                   'button', 'layoutOpts'
                            'Colours and fonts...',        'button', 'colourOpts'}
                        'opts',  'Options', {
                            'Options...',                  'button', 'optionsNow'}
                        'about', 'About and help', {
                            'Help',                        'button', 'helpNow'
                            'About iElectrodes',           'button', 'aboutNow'}
                        };
                case 'Localize'
                    % The design notes of 12 November make this step a
                    % choice: "Localize -> Switch (Clustering or
                    % Modeling)", then "Clustering and Indexing (if
                    % clustering selected)" and "Fit a model (if grid fit
                    % selected)". They are two ways to the same array and
                    % they are not used together - one finds the contacts
                    % in the voxels and numbers them, the other fits a
                    % model of the array to the voxels and so needs no
                    % contacts at all - so only the chosen one is built.
                    % IELEC.FITARRAY says the same thing from the other
                    % side: the contacts in progress are not touched by a
                    % fit, and a fit is held only to anchors.
                    %
                    % What they share is the threshold above the switch,
                    % which both read, and the kind and size of the array,
                    % which both ask for in the words of their own route:
                    % the notes list "Type and size options" under the
                    % indexing and "Types" with "Electrode distance" under
                    % the fit. The spacing is only the fit's question -
                    % the contacts of an indexing are already placed, so
                    % how far apart they should be is not asked.
                    spec = {
                        'method',    'How to find the contacts', {
                            'Clustering / Modeling', 'segment', 'localizeMode'}
                        'threshold', 'CT threshold', {
                            'CT threshold, low and high', 'range', 'ctRange'
                            'Denoise (voxels)',           'spin',  'denoise'
                            'Brush to select voxels',     'state', 'selectVoxels'}
                        };
                    if strcmp(app.LocalizeMode, 'Clustering')
                        spec = [spec; {
                            'cluster', 'Clustering and indexing', {
                            'Contacts to find',           'spin',    'nContacts'
                            'Cluster',                    'accent',  'clusterNow'
                            'Add contact by hand',        'button',  'addByHand'
                            'Delete / Clear / Undo',      'triple',  'editContacts'
                            '',                           'count',   'contactCount'
                            'Type',                       'segment', 'arrayType'
                            'Rows / Columns',             'numbers', 'lattice'
                            'Index the contacts',         'button',  'indexNow'}}];
                    else
                        spec = [spec; {
                            'gridfit', 'Fit a model (GridFit)', {
                            'Type',                       'segment', 'arrayType'
                            'Rows / Columns / Spacing',   'numbers', 'lattice'
                            'Add anchor by hand',         'button',  'addAnchor'
                            'Delete anchor / Undo',       'pair',    'editAnchors'
                            '',                           'count',   'anchorCount'
                            'Fit the model',              'accent',  'fitNow'}}];
                    end
                case 'Arrays'
                    spec = {
                        'name',     'Name the contacts', {
                            'Base name',                  'edit',   'baseName'
                            'Name / Name from a list',    'pair',   'naming'
                            'Rotate left / Rotate right', 'pair',   'rotate'
                            'Flip L-R / Flip U-D / Reverse', 'triple', 'flips'
                            'Index by hand',              'button', 'byHand'}
                        'arraylist', 'Arrays in this project', {
                            'arrays',                     'table',  'arrayTable'
                            'Remove array',               'button', 'removeArray'}
                        };
                case 'Anatomy'
                    spec = {
                        'atlas',    'Anatomical labelling', {
                            'Anatomy from',               'segment',  'anatomySpace'
                            'Inclusion distance, voxels', 'spin',     'labelRadius'
                            'Inclusion mode',             'dropdown', 'inclusionMode'
                            'Label the contacts',         'accent',   'labelNow'}
                        'shift',    'Brain shift', {
                            'Build the envelope',         'button',   'buildNow'
                            'Project the arrays',         'accent',   'projectNow'}
                        };
                case 'Planning'
                    spec = {
                        'newplan',  'A new target', {
                            'Rows / Columns / Spacing',   'numbers'
                            'New planning grid',          'accent'
                            'New depth electrode',        'button'}
                        'place',    'Place and aim', {
                            'Move',                       'triple'
                            'Rotate',                     'pair'
                            'Azimuth / Elevation',        'pair'
                            'Fit to the envelope',        'button'}
                        };
                case 'Export'
                    spec = {
                        'exp',      'Write the contacts out', {
                            'Format',                     'dropdown', 'exportFormat'
                            'Coordinates',                'segment',  'exportCoordinates'
                            'Write the file',             'accent',   'exportNow'}
                        };
            end

            heights = cell(1, size(spec,1));
            for k = 1:size(spec, 1)
                app.addSection(k, spec{k,1}, spec{k,2}, spec{k,3});
                heights{k} = 'fit';
            end
            app.StepStack.RowHeight = heights;
            if app.Brushing
                % the button that turned brushing on has just been deleted,
                % so nothing is left to turn it off with
                brush(app.UIFigure, 'off');
                app.Brushing = false;
            end
            app.wireStep(name);
            app.applyTheme();
        end

        function wireStep(app, name)
            % What a control does is the window's, not the section builder's:
            % the builder makes the shape, this says what it means.
            switch name
                case 'Project'
                    app.Controls.newProject.ButtonPushedFcn = ...
                        @(~,~) app.newProjectPressed();
                    both = app.Controls.openSave;
                    both(1).ButtonPushedFcn = @(~,~) app.openProject();
                    both(2).ButtonPushedFcn = @(~,~) app.saveProject();

                    % one method for all six, because they differ only in
                    % the filter, the field and the function
                    loads = {'fileCT',       'ct'
                             'fileMask',     'mask'
                             'fileAtlas',    'atlas'
                             'filePial',     'pial'
                             'fileEnvelope', 'envelope'
                             'fileAnnot',    'annotations'};
                    for k = 1:size(loads, 1)
                        what = loads{k,2};
                        app.Controls.(loads{k,1}).ButtonPushedFcn = ...
                            @(~,~) app.loadFilePressed(what);
                    end

                    app.Controls.dummyMask.ButtonPushedFcn = ...
                        @(~,~) app.dummyMaskPressed();
                    app.Controls.trimNow.ButtonPushedFcn = ...
                        @(~,~) app.trimPressed();

                    % The old window asked this in a dialog after the two
                    % file names and recommended Yes (electrodes_gui.m
                    % :1256). A checkbox that is already ticked says the
                    % same thing without stopping to ask every time.
                    app.Controls.centreSurfaces.Value = true;
                    app.Controls.centreSurfaces.Tooltip = ['Move the ' ...
                        'surfaces to the centre of the MRI as they are ' ...
                        'read. Applies to the surfaces, the envelope ' ...
                        'and the annotations.'];

                    app.markFiles();

                case 'iElectrodes'
                    % Four of the five did nothing as menu items and do
                    % nothing here. Disabled rather than silent: a button
                    % that looks live and does nothing is the thing this
                    % window has been getting wrong.
                    for n = {'layoutOpts', 'colourOpts', 'optionsNow', 'helpNow'}
                        app.Controls.(n{1}).Enable = 'off';
                    end
                    app.Controls.colourOpts.Tooltip = ...
                        'Light and dark are on the switch at the top right';
                    app.Controls.optionsNow.Tooltip = ...
                        'will call ielec.setOptions';
                    app.Controls.aboutNow.ButtonPushedFcn = ...
                        @(~,~) app.aboutPressed();

                case 'Localize'
                    r = app.Controls.ctRange;
                    % A step's controls are built fresh each time it is
                    % shown, so put back what was set the last time it was:
                    % otherwise the boxes would read 2500 and 4000 over a
                    % voxel view made with something else, and a number on
                    % screen that does not describe what is beside it is
                    % worse than no number.
                    if ~isempty(app.Thr)
                        r(1).Value = app.Thr(1);
                        r(2).Value = app.Thr(2);
                        app.Controls.denoise.Value = app.DenoiseK;
                        % and the voxels those numbers describe, which were
                        % not worked out while this step was hidden
                        if isempty(app.Scatter), app.applyThreshold(); end
                    end
                    r(1).ValueChangedFcn = @(~,~) app.applyThreshold();
                    r(2).ValueChangedFcn = @(~,~) app.applyThreshold();
                    app.Controls.denoise.ValueChangedFcn = ...
                        @(~,~) app.applyThreshold();
                    app.Controls.selectVoxels.ValueChangedFcn = ...
                        @(src,~) app.selectVoxelsPressed(src);
                    app.Controls.denoise.Limits = [1 5];   % as the old slider

                    % Which of the two routes this step is showing. Depth
                    % and Clustering are what it starts on: clustering is
                    % how a depth electrode is found, where a grid is
                    % usually found by fitting the model to it.
                    modes = app.Controls.localizeMode;
                    for i = 1:numel(modes)
                        modes(i).Value = ...
                            strcmp(modes(i).Text, app.LocalizeMode);
                        modes(i).ValueChangedFcn = ...
                            @(src,~) app.localizeModePressed(src);
                    end

                    % Three state buttons are three switches until
                    % something makes them one choice. Which one is down
                    % is APP.ARRAYKIND rather than the buttons, because
                    % both routes ask for the kind and the step is rebuilt
                    % between them.
                    kinds = app.Controls.arrayType;
                    for i = 1:numel(kinds)
                        kinds(i).Value = ...
                            strcmp(kinds(i).Text, app.ArrayKind);
                        kinds(i).ValueChangedFcn = ...
                            @(src,~) app.pickArrayKind(src);
                    end

                    % The boxes are a view of APP.LATTICE, and they start
                    % at 1. The limits keep out what the layer would
                    % refuse anyway - a zero, a negative or a fractional
                    % count, and a spacing of zero - so that the complaint
                    % arrives at the box rather than out of
                    % IELEC.FITARRAY's cfg check.
                    %
                    % WHAT THEY DO NOT KEEP OUT is the default itself:
                    % pressing Fit without touching them still builds a
                    % one-contact depth 1 mm long and still reports it as
                    % a success, which is a wrong array that looks like a
                    % right one. The old window asked in an empty dialog,
                    % so an untouched box was a complaint rather than a
                    % number, and that is still worth having here.
                    box = app.Controls.lattice;
                    for i = 1:min(numel(box), 2)
                        box(i).Limits = [1 Inf];   % rows, then columns
                        box(i).RoundFractionalValues = 'on';
                        box(i).Value = app.Lattice(i);
                    end
                    if numel(box) >= 3
                        box(3).Limits = [0 Inf];   % spacing, in mm
                        box(3).LowerLimitInclusive = 'off';
                        box(3).Value = app.Lattice(3);
                    end
                    for i = 1:numel(box)
                        box(i).ValueChangedFcn = ...
                            @(~,~) app.latticeChanged();
                    end
                    app.showLatticeBoxes();

                    if strcmp(app.LocalizeMode, 'Clustering')
                        app.Controls.nContacts.Limits = [1 Inf];
                        app.Controls.clusterNow.ButtonPushedFcn = ...
                            @(~,~) app.clusterPressed();
                        app.Controls.addByHand.ButtonPushedFcn = ...
                            @(~,~) app.addHere('contacts', 'contact');

                        % Delete, Clear and Undo, left to right
                        edit = app.Controls.editContacts;
                        edit(1).ButtonPushedFcn = @(~,~) app.removeHere();
                        edit(2).ButtonPushedFcn = @(~,~) app.clearHere();
                        edit(3).ButtonPushedFcn = @(~,~) app.undoHere();

                        app.Controls.indexNow.ButtonPushedFcn = ...
                            @(~,~) app.indexPressed();
                    else
                        % An anchor is a point a fit is held to. It is the
                        % same call as a contact by hand, into the other
                        % list - IELEC.ADDCOORDINATE's cfg.group - and the
                        % views already draw work.anchors as squares.
                        app.Controls.addAnchor.ButtonPushedFcn = ...
                            @(~,~) app.addHere('anchors', 'anchor');

                        % An anchor that can be put down and not picked up
                        % is a trap, which is REMOVEHERE's own reason for
                        % looking at the anchors at all: work.anchors
                        % reaches the .iel, and one left in it silently
                        % holds the next fit to itself. Before the switch
                        % the other section's Delete, Clear and Undo were
                        % on screen beside Add anchor; they are not any
                        % more, so this route carries its own two.
                        %
                        % Delete here names the anchors and takes nothing
                        % else. The contacts in progress are not drawn as
                        % a count on this route, so a Delete that took one
                        % of them - which is what the other route's does
                        % first - would take the thing the user cannot
                        % see. Undo is the same call either way:
                        % IELEC.UNDOCOORDINATES swaps the anchors along
                        % with the contacts.
                        anchorEdit = app.Controls.editAnchors;
                        anchorEdit(1).ButtonPushedFcn = ...
                            @(~,~) app.removeHere('anchors');
                        anchorEdit(2).ButtonPushedFcn = ...
                            @(~,~) app.undoHere();

                        app.Controls.fitNow.ButtonPushedFcn = ...
                            @(~,~) app.fitPressed();
                    end

                    app.showCounts();

                case 'Anatomy'
                    app.showAnatomySpace();

                    % The session's own labelling settings, so the boxes
                    % say what the next press will actually use.
                    %
                    % The radius is whole numbers: ANATOMICLABELFS uses it
                    % as an index offset into the parcellation, so 2.5
                    % reaches MATLAB as a fractional subscript and raises
                    % where a complaint belongs. The ceiling is the same
                    % one the old configuration file suggests is sane; a
                    % typed 999 would run off the end of the volume.
                    opt = fieldOrStruct(app.Work, 'options');
                    app.Controls.labelRadius.Limits = [0 20];
                    app.Controls.labelRadius.RoundFractionalValues = 'on';
                    if isfield(opt, 'atlasLabelingRadio')
                        app.Controls.labelRadius.Value = opt.atlasLabelingRadio;
                    end
                    % left alone when the session holds no mode, rather
                    % than asserting one it does not have
                    if isfield(opt, 'atlasLabelingMode')
                        if strcmp(opt.atlasLabelingMode, 'mode')
                            app.Controls.inclusionMode.Value = 'most probable';
                        else
                            app.Controls.inclusionMode.Value = 'probabilistic';
                        end
                    end

                    app.Controls.labelNow.ButtonPushedFcn = ...
                        @(~,~) app.labelPressed();
                    app.Controls.buildNow.ButtonPushedFcn = ...
                        @(~,~) app.buildEnvelopePressed();
                    app.Controls.projectNow.ButtonPushedFcn = ...
                        @(~,~) app.projectPressed();

                case 'Export'
                    coords = app.Controls.exportCoordinates;
                    for i = 1:numel(coords)
                        coords(i).Value = strcmp(coords(i).Text, 'contacts');
                        coords(i).ValueChangedFcn = ...
                            @(src,~) app.pickOne(src, 'exportCoordinates');
                    end
                    app.Controls.exportFormat.ValueChangedFcn = ...
                        @(~,~) app.showCoordinateChoice();
                    app.showCoordinateChoice();

                    app.Controls.exportNow.ButtonPushedFcn = ...
                        @(~,~) app.exportPressed();

                case 'Arrays'
                    % whole rows, and said before the table is filled:
                    % FILLARRAYTABLE puts the selection on the array the
                    % window is showing, and a row number is not a valid
                    % selection while the table still selects cells
                    app.Controls.arrayTable.SelectionType = 'row';
                    app.Controls.arrayTable.Multiselect = 'off';
                    app.fillArrayTable();
                    app.Controls.arrayTable.SelectionChangedFcn = ...
                        @(src,~) app.arrayPicked(src);
                    app.Controls.removeArray.ButtonPushedFcn = ...
                        @(~,~) app.removeArrayPressed();

                    % the first of the pair; the second reads a file and
                    % is not wired yet
                    naming = app.Controls.naming;
                    naming(1).ButtonPushedFcn = @(~,~) app.namePressed();
                    naming(2).Enable = 'off';

                    % the name the selected array already has, so the box
                    % says what is true rather than nothing
                    app.showSelectedName();

                    % IELEC.REORDERARRAY's five named changes, left to
                    % right as the labels read them
                    turn = app.Controls.rotate;
                    turn(1).ButtonPushedFcn = ...
                        @(~,~) app.reorderPressed('rotateLeft');
                    turn(2).ButtonPushedFcn = ...
                        @(~,~) app.reorderPressed('rotateRight');

                    flip = app.Controls.flips;
                    flip(1).ButtonPushedFcn = ...
                        @(~,~) app.reorderPressed('flipLeftRight');
                    flip(2).ButtonPushedFcn = ...
                        @(~,~) app.reorderPressed('flipUpDown');
                    flip(3).ButtonPushedFcn = ...
                        @(~,~) app.reorderPressed('reverse');

                    % and the sixth change, which is not a named one
                    app.Controls.byHand.ButtonPushedFcn = ...
                        @(~,~) app.indexByHandPressed();

            end

            % the view block belongs to no step, so it is wired once, the
            % first time its controls exist
            for n = {'pial', 'atlasSurface', 'contactLabels', 'planned', ...
                     'envelope3d', 'pickSlice', 'slicePlanes', 'model3d', ...
                     'projected', 'opacity'}
                if isfield(app.Controls, n{1}) && ...
                        isempty(app.Controls.(n{1}).ValueChangedFcn)
                    app.Controls.(n{1}).ValueChangedFcn = ...
                        @(~,~) app.draw3D();
                end
            end
        end

        function applyThreshold(app)
            %APPLYTHRESHOLD  The CT voxels bright enough to be contacts.
            %
            %   The two numbers are intensities in the CT's own units, which
            %   is what IELEC.THRESHOLDCT takes and what its history records:
            %   a threshold has to mean the same thing without the control
            %   that set it. The old window kept sliders in fractions of the
            %   CT range and converted on the way in; this one does not
            %   convert, so what is on screen is what was recorded.
            if ~app.hasCT(), return, end

            r = app.Controls.ctRange;
            app.Thr      = [r(1).Value, r(2).Value];
            app.DenoiseK = app.Controls.denoise.Value;

            cfg = [];
            cfg.lowThreshold  = app.Thr(1);
            cfg.highThreshold = app.Thr(2);
            cfg.denoiseKernel = app.DenoiseK;
            cfg.maxCount      = app.maxVoxelsToPlot();

            try
                [app.Project, app.Work] = ielec.thresholdCT( ...
                    cfg, app.Project, app.Work);
            catch ME
                app.showMessage(ME.message);
                return
            end
            app.drawVoxels();
        end

        function drawVoxels(app)
            ax = app.Views.voxels.axes;

            % as in DRAW3D: a threshold moving is not a reason to undo a
            % cloud the user turned to line a region up before brushing it
            keep = [];
            if ~app.FrameVoxelsNext && ~isempty(ax.Children)
                keep = struct('pos', ax.CameraPosition, ...
                              'tgt', ax.CameraTarget, ...
                              'up',  ax.CameraUpVector, ...
                              'va',  ax.CameraViewAngle, ...
                              'x',   ax.XLim, 'y', ax.YLim, 'z', ax.ZLim);
            end

            cla(ax);
            app.Scatter = [];

            crd = [];
            if isfield(app.Work, 'candidateVoxels')
                crd = app.Work.candidateVoxels;
            end
            if isempty(crd)
                app.Views.voxels.caption.Text = 'nothing above the threshold';
                return
            end

            % coloured by how bright each voxel is, as the old view had it:
            % a contact and a skull screw are both above the threshold and
            % the colour is what tells them apart
            app.Scatter = scatter3(ax, crd(:,1), crd(:,2), crd(:,3), 20, ...
                app.Work.candidateValues, 'o', 'filled');

            % A colourmap, not grey: what separates a contact from a skull
            % screw here is how bright it is, and grey points on a cloud of
            % grey points say nothing. TURBO runs the whole way round, so
            % the brightest band is unmistakable at a glance.
            colormap(ax, turbo);

            % Most candidates sit just above the low threshold, so mapping
            % the colours over the full range leaves nearly all of them in
            % the same dark band. Clipped to the middle 96 per cent, the
            % map spends its range where the voxels actually are.
            sv = sort(double(app.Work.candidateValues(:)));
            lo = sv(max(1, round(0.02 * numel(sv))));
            hi = sv(max(2, round(0.98 * numel(sv))));
            if hi > lo, clim(ax, [lo hi]); end

            % turning the cloud is how an array is told from a skull screw,
            % and it is also how a region is lined up before brushing it
            enableDefaultInteractivity(ax);
            ax.Interactions = [rotateInteraction, zoomInteraction];
            if isempty(keep)
                view(ax, -135, 25);
                axis(ax, 'image');
                app.FrameVoxelsNext = false;
            else
                ax.DataAspectRatio = [1 1 1];
                ax.XLim = keep.x; ax.YLim = keep.y; ax.ZLim = keep.z;
                ax.CameraPosition  = keep.pos;
                ax.CameraTarget    = keep.tgt;
                ax.CameraUpVector  = keep.up;
                ax.CameraViewAngle = keep.va;
            end
            ax.XTick = []; ax.YTick = []; ax.ZTick = [];
            app.Views.voxels.caption.Text = sprintf('%d voxels', size(crd,1));
        end

        function selectVoxelsPressed(app, src)
            %SELECTVOXELSPRESSED  Brush the voxel view, then take what is brushed.
            %
            %   Down turns brushing on so a region can be dragged out in the
            %   voxel view; up takes what was brushed. The old window had
            %   the brush on the figure toolbar and a separate button; the
            %   design notes take the toolbar away, so the one button is
            %   both halves of the same act.
            if ~app.hasCT() || isempty(app.Scatter)
                src.Value = false;
                app.showMessage('Threshold the CT first - there are no voxels to select.');
                return
            end

            if src.Value
                app.Brushing = true;
                brush(app.UIFigure, 'on');
                src.Text = 'Take the brushed voxels';
                app.showMessage('Brushing on: drag a region in the voxel view.');
                return
            end

            brush(app.UIFigure, 'off');
            app.Brushing = false;
            src.Text = 'Brush to select voxels';

            idx = logical(app.Scatter.BrushData);
            if isempty(idx) || ~any(idx)
                app.showMessage('Nothing was brushed, so nothing was selected.');
                return
            end
            if numel(idx) ~= size(app.Work.candidateVoxels, 1)
                % the plot and the candidates are made together, so this
                % cannot happen; if they ever disagree, refuse rather than
                % take the wrong voxels
                app.showMessage('The brush does not match the voxels shown. Threshold again.');
                return
            end

            [app.Project, app.Work] = ielec.selectVoxels( ...
                struct('indices', idx), app.Project, app.Work);
            app.showMessage(sprintf('%d of %d voxels selected.', ...
                sum(idx), numel(idx)));
            app.Views.voxels.caption.Text = sprintf('%d of %d selected', ...
                sum(idx), numel(idx));
        end

        function yes = hasCT(app)
            yes = ~isempty(app.Mixed) && isfield(app.Project, 'TAC') && ...
                  ~isempty(app.Project.TAC) && isfield(app.Controls, 'ctRange');
        end

        function n = maxVoxelsToPlot(~)
            %MAXVOXELSTOPLOT  How many points the voxel view will take.
            %
            %   From app/config/defaultDisplayOptions.m, which is where the
            %   old window reads it and where the backend's own warning
            %   tells the user to change it. It used to look in
            %   work.options, which is the processing options and has never
            %   held this - so the test never passed, the hard-coded number
            %   was always used, and the warning pointed at a file this
            %   window did not read.
            options = defaultDisplayOptions(struct());
            n = options.scatter3D_elem_limit;
        end

        % ----------------------------------------------------------
        function addSection(app, row, name, title, rows, parent)
            if nargin < 6 || isempty(parent)
                parent = app.StepStack;
            end
            if row == 0
                % row 0 means "the next free one in this container"
                used = 0;
                f = fieldnames(app.Sections);
                for i = 1:numel(f)
                    if app.Sections.(f{i}).parent == parent
                        used = used + 1;
                    end
                end
                row = used + 1;
            end
            % A section of the view block is quieter than a step's own.
            % Those three apply to every step, so they sit under every
            % step - the design notes make them a peer of Localization
            % rather than one of the five - and three bold bars under each
            % step's controls read as more of the step than they are. They
            % keep their place and give up their weight: a thinner bar, a
            % lighter face, and a header that blends into the panel rather
            % than standing on it like a button to press.
            quiet = ~isempty(app.ViewBlock) && isvalid(app.ViewBlock) && ...
                    isequal(parent, app.ViewBlock);

            p = uipanel(parent);
            p.Layout.Row    = row;
            p.Layout.Column = 1;

            g = uigridlayout(p, [2 1]);
            if quiet
                g.RowHeight = {20, 'fit'};
            else
                g.RowHeight = {24, 'fit'};
            end
            g.ColumnWidth = {'1x'};
            g.Padding     = [8 8 8 8];
            g.RowSpacing  = 6;

            head = uibutton(g, 'Text', headerText(title, true));
            head.Layout.Row = 1;
            head.HorizontalAlignment = 'left';
            if quiet
                head.Tag        = 'quiet';
                head.FontSize   = 10;
                head.FontWeight = 'normal';
            else
                head.FontSize   = 11;
                head.FontWeight = 'bold';
            end

            % What a folded bar comes to: the padding above and below, the
            % header itself, and the spacing between the two rows. It was
            % the literal 46, which is that sum for a 24-point header - so
            % a 20-point one carried four points of slack, in the state
            % these three are usually in.
            folded = g.Padding(2) + g.RowHeight{1} + g.RowSpacing + g.Padding(4);

            inner = uigridlayout(g, [size(rows,1) 1]);
            inner.Layout.Row  = 2;
            inner.ColumnWidth = {'1x'};
            inner.Padding     = [0 0 0 0];
            inner.RowSpacing  = 6;

            h = cell(1, size(rows,1));
            for k = 1:size(rows, 1)
                h{k} = 26;
                nm = '';
                if size(rows, 2) >= 3, nm = rows{k,3}; end
                c = app.makeControl(inner, rows{k,1}, rows{k,2}, nm);
                c.Layout.Row = k;
                if strcmp(rows{k,2}, 'table'), h{k} = 130; end
            end
            inner.RowHeight = h;

            app.Sections.(name) = struct('folded', folded, ...
                'panel', p, 'head', head, ...
                                         'inner', inner, 'open', true, ...
                                         'row', row, 'parent', parent, ...
                                         'sizer', [], 'title', title);
            head.ButtonPushedFcn = @(~,~) app.toggleSection(name);
        end

        function c = makeControl(app, parent, label, kind, name)
            if nargin < 5, name = ''; end
            switch kind
                case 'button'
                    c = uibutton(parent, 'Text', label);
                case 'accent'
                    c = uibutton(parent, 'Text', label);
                    c.Tag = 'accent';
                case 'state'
                    c = uibutton(parent, 'state', 'Text', label);
                case 'check'
                    c = uicheckbox(parent, 'Text', label);
                case {'pair', 'triple'}
                    % One button per name in the label, not one per the
                    % kind's number. A label with fewer names than buttons
                    % used to put the whole label in every spare one, so
                    % "Move" as a triple came out as three buttons all
                    % saying Move.
                    bits = strsplit(label, {' / ', ' and '});
                    bits = cellfun(@strtrim, bits, 'UniformOutput', false);
                    n    = min(numel(bits), 2 + strcmp(kind, 'triple'));
                    c = uigridlayout(parent, [1 n]);
                    c.Padding = [0 0 0 0];
                    c.ColumnSpacing = 4;
                    for i = 1:n
                        uibutton(c, 'Text', bits{i});
                    end
                case 'file'
                    % A load button, and beside it whether the project has
                    % that file yet - the tick or cross the design notes of
                    % 12 November ask for. MARKFILES writes them; the tick
                    % is CHAR rather than the character itself, as the dot
                    % in STATUSLINE is, so the file stays plain text.
                    c = uigridlayout(parent, [1 2]);
                    c.Padding = [0 0 0 0];
                    c.ColumnWidth = {'1x', 22};
                    c.ColumnSpacing = 4;
                    uibutton(c, 'Text', label);
                    m = uilabel(c, 'Text', '', 'HorizontalAlignment', 'center');
                    m.Tooltip = 'whether the project has this yet';
                    if ~isempty(name)
                        app.Marks.(name) = m;
                    end
                case 'count'
                    % A read-out rather than a control: how many contacts
                    % are in progress, or how many anchors are set.
                    % SHOWCOUNTS writes the whole line, the number and
                    % what it counts together, because a caption on the
                    % left and a number on the right is the shape of
                    % every box above it that is there to be typed in.
                    c = uilabel(parent, 'Text', label);
                case 'range'
                    c = uigridlayout(parent, [1 3]);
                    c.Padding = [0 0 0 0];
                    c.ColumnWidth = {'1x', 70, 70};
                    uilabel(c, 'Text', label);
                    uieditfield(c, 'numeric', 'Value', 2500);
                    uieditfield(c, 'numeric', 'Value', 4000);
                case 'spin'
                    c = uigridlayout(parent, [1 2]);
                    c.Padding = [0 0 0 0];
                    c.ColumnWidth = {'1x', 80};
                    uilabel(c, 'Text', label);
                    uispinner(c, 'Value', 1, 'Limits', [1 Inf]);
                case 'edit'
                    c = uigridlayout(parent, [1 2]);
                    c.Padding = [0 0 0 0];
                    c.ColumnWidth = {'1x', 110};
                    uilabel(c, 'Text', label);
                    uieditfield(c, 'text');
                case 'dropdown'
                    c = uigridlayout(parent, [1 2]);
                    c.Padding = [0 0 0 0];
                    c.ColumnWidth = {'1x', 150};
                    uilabel(c, 'Text', label);
                    items = choicesFor(name);
                    if isempty(items)
                        d = uidropdown(c, 'Items', {'(not decided yet)'});
                        d.Enable = 'off';
                    else
                        uidropdown(c, 'Items', items);
                    end
                case 'numbers'
                    % three small numeric fields under one caption, which is
                    % what rows/columns/spacing is - three buttons said the
                    % opposite
                    bits = strsplit(label, ' / ');
                    c = uigridlayout(parent, [1 2 * numel(bits)]);
                    c.Padding = [0 0 0 0];
                    c.ColumnSpacing = 4;
                    w = cell(1, 2 * numel(bits));
                    for i = 1:numel(bits)
                        w{2*i-1} = 'fit';
                        w{2*i}   = 52;
                        uilabel(c, 'Text', strtrim(bits{i}));
                        uieditfield(c, 'numeric', 'Value', 1);
                    end
                    c.ColumnWidth = w;

                case 'slider'
                    c = uigridlayout(parent, [1 2]);
                    c.Padding = [0 0 0 0];
                    c.ColumnWidth = {'fit', '1x'};
                    uilabel(c, 'Text', label);
                    sl = uislider(c, 'Limits', [0 1], 'Value', 0.5);
                    sl.MajorTicks = [];  sl.MinorTicks = [];

                case 'model'
                    % the three ways the notes list of drawing a contact
                    c = uigridlayout(parent, [1 2]);
                    c.Padding = [0 0 0 0];
                    c.ColumnWidth = {'fit', '1x'};
                    uilabel(c, 'Text', label);
                    % "Rendered model" is in the design notes and is not
                    % built, so it is not on the list: a dropdown that
                    % offers something and then draws a dot instead is
                    % worse than a shorter dropdown.
                    uidropdown(c, 'Items', {'Dots', 'Spheres', 'True size'});

                case 'arrays'
                    c = uigridlayout(parent, [1 3]);
                    c.Padding = [0 0 0 0];
                    c.ColumnSpacing = 4;
                    uilabel(c, 'Text', label);
                    uibutton(c, 'state', 'Text', 'all');
                    uibutton(c, 'state', 'Text', 'current');

                case 'segment'
                    c = uigridlayout(parent, [1 max(1, numel(choicesFor(name)))]);
                    c.Padding = [0 0 0 0];
                    c.ColumnSpacing = 4;
                    items = choicesFor(name);
                    if isempty(items), items = {label}; end
                    for i = 1:numel(items)
                        b = uibutton(c, 'state', 'Text', items{i});
                        b.Enable = matlab.lang.OnOffSwitchState( ...
                            ~isempty(choicesFor(name)));
                    end
                case 'table'
                    c = uitable(parent, 'Data', cell(0,3), ...
                        'ColumnName', {'Array','Kind','n'});
                otherwise
                    c = uilabel(parent, 'Text', label);
            end
            if isprop(c, 'FontSize') && ~isa(c, 'matlab.ui.container.GridLayout')
                c.FontSize = app.Theme.fontSize;
            end

            % A named row is one a step is going to wire up, so keep what it
            % made: the control itself, or, for a row that is a little grid
            % of several, the ones that are not labels - left to right,
            % which is how the label reads them ("low and high"). By column
            % rather than by the order they were created, because the order
            % on screen is the one that is meant.
            if ~isempty(name)
                if isa(c, 'matlab.ui.container.GridLayout')
                    kids = c.Children;
                    kids = kids(~arrayfun( ...
                        @(x) isa(x, 'matlab.ui.control.Label'), kids));
                    [~, order] = sort(arrayfun(@(x) x.Layout.Column, kids));
                    app.Controls.(name) = kids(order);
                else
                    app.Controls.(name) = c;
                end
            end
        end

        function [panel, inner, head] = panelWithHeader(app, parent, name, title)
            %PANELWITHHEADER  A panel whose title bar is a button that folds it.
            %
            %   Which panels fold is not a choice made here - the design
            %   notes say it panel by panel: 2D, 3D and Navigation are
            %   "(collapsible)", Contacts "should be collapsible", Messages
            %   is "collapsible, make smaller, narrower". The cursor box is
            %   "always visible", which is about it always being THERE
            %   rather than about it being fixed open, so it folds too.
            panel = uipanel(parent);
            g = uigridlayout(panel, [2 1]);
            g.RowHeight   = {24, '1x'};
            g.ColumnWidth = {'1x'};
            g.Padding     = [8 8 8 8];
            g.RowSpacing  = 6;

            head = uibutton(g, 'Text', headerText(title, true));
            head.Layout.Row = 1;
            head.HorizontalAlignment = 'left';
            head.FontSize   = 11;
            head.FontWeight = 'bold';

            inner = uigridlayout(g, [1 1]);
            inner.Layout.Row  = 2;
            inner.ColumnWidth = {'1x'};
            inner.Padding     = [0 0 0 0];
            inner.RowSpacing  = 6;

            app.Sections.(name) = struct('panel', panel, 'head', head, ...
                'inner', inner, 'open', true, 'row', 0, 'parent', parent, ...
                'sizer', [], 'title', title);
            head.ButtonPushedFcn = @(~,~) app.toggleSection(name);
        end

        function toggleSection(app, name)
            s = app.Sections.(name);
            s.open = ~s.open;
            app.Sections.(name) = s;
            s.inner.Visible = matlab.lang.OnOffSwitchState(s.open);

            % Built from the title, not sliced off the text that is there.
            % Editing the text in place cost it a character every toggle -
            % two spaces and an arrow replacing two spaces, an arrow and
            % three spaces - so three folds of a panel and its name started
            % losing letters.
            s.head.Text = headerText(s.title, s.open);
            if ~isempty(s.sizer)
                % a panel that is not a row of a stack says for itself what
                % its size becomes - the contacts shrink a fixed row, the
                % two at the foot share one
                s.sizer(s.open);
            elseif s.open
                s.parent.RowHeight{s.row} = 'fit';
            else
                s.parent.RowHeight{s.row} = foldedHeight(s);
            end
        end

        function setSectionTitle(app, name, title)
            %SETSECTIONTITLE  Rename a panel without disturbing its arrow.
            %
            %   The contact panel puts the array's name in its header, and
            %   it does it on every cursor move. Writing the header text
            %   directly put the open arrow back each time, so a folded
            %   panel showed the arrow for an open one - and the arrow is
            %   what the user clicked to fold it.
            s = app.Sections.(name);
            s.title = title;
            app.Sections.(name) = s;
            s.head.Text = headerText(title, s.open);
        end

        function setSizer(app, name, fcn)
            s = app.Sections.(name);
            s.sizer = fcn;
            app.Sections.(name) = s;
        end

        function sizeFootRow(app)
            % the cursor box and the messages share a row, so it is only
            % short when both are folded
            open = app.Sections.cursor.open || app.Sections.messages.open;
            if open
                app.LeftCol.RowHeight{2} = app.FOOTHEIGHT;
            else
                app.LeftCol.RowHeight{2} = 46;
            end
        end

        % ----------------------------------------------------------
        function buildStatusBar(app)
            app.StatusBar = uigridlayout(app.Root, [1 2]);
            app.StatusBar.Layout.Row = 3;
            app.StatusBar.ColumnWidth = {'1x', 'fit'};
            app.StatusBar.RowHeight   = {'1x'};
            app.StatusBar.Padding     = [2 0 2 0];

            app.Chips = uilabel(app.StatusBar, 'Text', app.statusLine());
            app.Chips.Layout.Column = 1;
            app.Chips.FontSize = 11;

            app.CountLabel = uilabel(app.StatusBar, 'Text', app.countLine());
            app.CountLabel.Layout.Column = 2;
            app.CountLabel.FontSize = 11;
            app.CountLabel.HorizontalAlignment = 'right';
        end

        % ----------------------------------------------------------
        function switchTheme(app, which)
            if strcmp(which, 'dark')
                app.Theme = ielecTheme('clinicalDark');
            else
                app.Theme = ielecTheme('clinical');
            end
            app.applyTheme();

            % APPLYTHEME colours the controls and the axes; what is drawn
            % inside them keeps the old theme's colours until it is drawn
            % again - most visibly the pick marker, which is the theme's
            % cross colour.
            if ~isempty(app.Mixed)
                app.redrawPlanes();
                app.draw3D();
            end
        end

        function applyTheme(app)
            t = app.Theme;
            app.UIFigure.Color = t.bg;
            app.themeTree(app.UIFigure, t);

            for g = [app.Root, app.TopBar, app.Body, app.LeftCol, ...
                     app.ViewGrid, app.RightCol, app.StepStack, app.StatusBar]
                g.BackgroundColor = t.bg;
            end

            % the tab that is current wears the accent
            for k = 1:numel(app.TABS)
                b = app.StepButtons.(app.TABS{k});
                if b.Value
                    b.BackgroundColor = t.acc;
                    b.FontColor       = t.accInk;
                else
                    b.BackgroundColor = t.panel;
                    b.FontColor       = t.ink2;
                end
            end

            % the viewports are dark in both themes: an image is read
            % against black whatever the window does
            v = fieldnames(app.Views);
            for k = 1:numel(v)
                ax = app.Views.(v{k}).axes;
                if ismember(v{k}, {'voxels', 'threeD'})
                    % No backdrop and no box. A 3-D axes draws its box as
                    % a wire prism, and a prism behind a brain is scenery
                    % nobody asked for: the brain and the voxel cloud sit
                    % on the panel itself.
                    ax.Color = 'none';
                    axis(ax, 'off');
                else
                    % a slice is read against black, whatever the window does
                    ax.Color  = t.view;
                    ax.XColor = t.view;
                    ax.YColor = t.view;
                end
                app.Views.(v{k}).caption.FontColor = t.mut;
            end

            app.ThemeSwitch.FontColor = t.ink2;
            app.Chips.FontColor      = t.mut;
            app.CountLabel.FontColor = t.mut;
            app.FileLabel.FontColor  = t.mut;
        end

        function themeTree(app, node, t)
            kids = allchild(node);
            for k = 1:numel(kids)
                c = kids(k);
                switch class(c)
                    case 'matlab.ui.container.Panel'
                        c.BackgroundColor = t.panel;
                        c.ForegroundColor = t.mut;
                        c.HighlightColor  = t.line;
                        c.FontSize        = 11;
                    case 'matlab.ui.container.GridLayout'
                        c.BackgroundColor = t.panel;
                    case 'matlab.ui.control.Label'
                        c.FontColor = t.ink2;
                    case {'matlab.ui.control.Button', ...
                          'matlab.ui.control.StateButton'}
                        if strcmp(c.Tag, 'accent')
                            c.BackgroundColor = t.acc;
                            c.FontColor       = t.accInk;
                        elseif strcmp(c.Tag, 'quiet')
                            % blends into the panel rather than standing
                            % on it, and in the muted ink the panel
                            % titles use
                            c.BackgroundColor = t.panel;
                            c.FontColor       = t.mut;
                        else
                            c.BackgroundColor = t.panel2;
                            c.FontColor       = t.ink;
                        end
                    case 'matlab.ui.control.CheckBox'
                        c.FontColor = t.ink;
                    case {'matlab.ui.control.NumericEditField', ...
                          'matlab.ui.control.EditField', ...
                          'matlab.ui.control.Spinner', ...
                          'matlab.ui.control.DropDown', ...
                          'matlab.ui.control.ListBox'}
                        c.BackgroundColor = t.panel2;
                        c.FontColor       = t.ink;
                    case 'matlab.ui.control.TextArea'
                        c.BackgroundColor = t.panel2;
                        c.FontColor       = t.ink2;
                        c.FontName        = t.monoFont;
                    case 'matlab.ui.control.Table'
                        % BackgroundColor is the row striping; the face
                        % behind an empty table follows the parent, so the
                        % grid under it has to be themed as well
                        c.BackgroundColor = t.panel;
                        c.ForegroundColor = t.ink;
                        if isprop(c, 'Parent') && isprop(c.Parent, 'BackgroundColor')
                            c.Parent.BackgroundColor = t.panel;
                        end
                end
                if isprop(c, 'Children') && ~isempty(c.Children)
                    app.themeTree(c, t);
                end
            end
        end
    end
end

% ======================================================================
function items = choicesFor(name)
%CHOICESFOR  What a named dropdown or segment offers.
%
%   The values are the layer's own, not labels invented here: a control that
%   offers something the layer will not accept is a bug waiting for the day
%   it is wired. See the help of ielec.export and ielec.label.
%
%   A row that is not listed gets a control that is visibly not decided yet,
%   rather than another row's list. Three of them had another row's list -
%   an Export "Format" that offered atlas inclusion modes, and an "Atlas"
%   that offered electrode types - which a reader cannot tell from a bug in
%   the real thing.
switch name
    case 'exportFormat'                      % ielec.export, cfg.format
        items = {'structure', 'eeglab', 'fieldtrip', 'bids', ...
                 'bidsCoordinateSystem', 'labels', 'targetLabels'};
    case 'exportCoordinates'                 % ielec.export, cfg.coordinates
        items = {'contacts', 'projection'};
    case 'anatomySpace'                      % ielec.label, cfg.space
        items = {'Native', 'MNI'};
    case 'inclusionMode'
        % Readable here, two short strings in the layer: ielec.label takes
        % cfg.mode as 'mode' or 'prob'. Whoever wires this maps
        % 'most probable' -> 'mode' and 'probabilistic' -> 'prob'; the
        % layer refuses anything else, so a wrong mapping cannot pass
        % quietly.
        items = {'most probable', 'probabilistic'};
    case 'arrayType'                         % ielec.fitArray, cfg.type
        items = {'Grid', 'Strip', 'Depth'};
    case 'localizeMode'
        % The author's own two words for the switch of 12 November. Not
        % the layer's: which route the window offers is the window's
        % question, and the two end in the same ielec.acceptArray.
        items = {'Clustering', 'Modeling'};
    case 'model3d'
        items = {'Dots', 'Spheres', 'True size'};
    otherwise
        items = {};
end
end

function h = foldedHeight(s)
%FOLDEDHEIGHT  How tall a section is with nothing but its header showing.
%
%   The sections built by PANELWITHHEADER predate this and do not carry
%   the figure, so they keep the 46 that was written for them - which is
%   the same sum for a 24-point header.
if isfield(s, 'folded') && ~isempty(s.folded)
    h = s.folded;
else
    h = 46;
end
end

function txt = headerText(title, isOpen)
%HEADERTEXT  A panel header: the arrow that says which way it folds, then
%   the title in capitals. One place, so that the two are never built one
%   way and rewritten another.
arrow = char(9662);            % pointing down: open
if ~isOpen
    arrow = char(9656);        % pointing right: folded
end
txt = ['  ' arrow '   ' upper(title)];
end

function addToolboxPath()
%ADDTOOLBOXPATH  Put the toolbox on the path, as electrodes_gui.m does.
%
%   The window is found first - it has to be, or this would not be running -
%   and everything it calls is found from there: the layer, the drawing
%   layer, the configuration, SPM. Without it, opening the window from a
%   folder that only has app/ui on the path gets as far as the first
%   ielec call and then stops, which is a poor way to start a demonstration.
%
%   Same five folders as the old window, each checked before it is added so
%   that a missing one is skipped rather than raising.
here = fileparts(mfilename('fullpath'));         % app/ui
root = fileparts(fileparts(here));               % the repository
for f = {'src', 'app', 'assets', 'third_party', 'priv'}
    thisFolder = fullfile(root, f{1});
    if isfolder(thisFolder)
        addpath(genpath(thisFolder));
    end
end

% electrodes_gui.m sets these right after the same five folders. Every
% volume this window loads goes through SPM, and SPM without its defaults
% set behaves differently from SPM with them - so the old window and the
% new one are not quietly doing two different things.
if exist('spm', 'file') == 2
    spm('defaults', 'PET');
end
end

function v = fieldOrEmpty(s, name)
if isfield(s, name) && ~isempty(s.(name))
    v = s.(name);
else
    v = {};
end
end

function n = countContacts(project)
n = 0;
arrays = fieldOrEmpty(project, 'electrodes');
for k = 1:numel(arrays)
    if isfield(arrays{k}, 'x')
        n = n + numel(arrays{k}.x);
    end
end
end

function v = fieldOrStruct(s, name)
% a struct field, or an empty struct - so ISFIELD on the result is safe
if isstruct(s) && isfield(s, name) && isstruct(s.(name))
    v = s.(name);
else
    v = struct();
end
end

function t = fieldOrText(s, name)
% a field that should be text, or '' - a planning file need not have it
if isstruct(s) && isfield(s, name) && (ischar(s.(name)) || isstring(s.(name)))
    t = char(s.(name));
else
    t = '';
end
end

function v = fieldOrNumber(s, name)
% one number, or empty. FIELDOREMPTY gives {} for a missing field, which is
% right for a list of arrays and wrong for a count, and FIELDORNUMERIC is
% for an N-by-3 of points. This is the one for rows, columns and the like.
if isstruct(s) && isfield(s, name) && isnumeric(s.(name)) && ...
        isscalar(s.(name))
    v = s.(name);
else
    v = [];
end
end

function v = fieldOrNumeric(s, name)
% an N-by-3 of points, or empty. fieldOrEmpty gives {} for a missing field,
% which is right for a list of arrays and wrong for a list of coordinates.
if isstruct(s) && isfield(s, name) && isnumeric(s.(name)) && ...
        size(s.(name), 2) == 3
    v = s.(name);
else
    v = [];
end
end

function yes = has(project, field)
% a field that is there and has something in it
yes = isfield(project, field) && ~isempty(project.(field));
end

function s = tick(yes)
if yes, s = 'yes'; else, s = '--'; end
end
