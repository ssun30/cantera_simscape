function ctsl_setup(mode)
    % Put the Cantera Simulink blocks and the Cantera MATLAB toolbox on the
    % path, load Cantera, and build the block library if it is missing.
    %
    % The Cantera MATLAB toolbox is used from the MATLAB path if it is already
    % there, otherwise from a Cantera checkout next to this repository
    % (../cantera/interfaces/matlab).
    arguments
        mode (1,1) string {mustBeMember(mode, ["inprocess", "outofprocess"])} = "inprocess"
    end
    root = fileparts(mfilename('fullpath'));
    addpath(fullfile(root, 'toolbox'));
    if isempty(which('ct.load'))
        sibling = fullfile(root, '..', 'cantera', 'interfaces', 'matlab');
        if ~isfolder(sibling)
            error('ctsl:setup', ...
                  'Cantera MATLAB toolbox not found. Add it to the MATLAB path first.');
        end
        addpath(genpath(sibling));
    end
    if ~ct.isLoaded
        ct.load(mode);
    end
    if ~isfile(fullfile(root, 'toolbox', 'cantera_lib.slx'))
        build_library();
    end
end
