function build_library()
    % Generate cantera_lib.slx: one masked block per Cantera object type.
    %
    % Each library block is a Level-2 MATLAB S-function block with a mask on
    % the block itself (not wrapped in a subsystem), so the wiring lookup in
    % CtslNetwork sees the masked block as the source of a line.
    here = fileparts(mfilename('fullpath'));
    lib = 'cantera_lib';
    if bdIsLoaded(lib)
        close_system(lib, 0);
    end
    new_system(lib, 'Library');

    addReactor(lib, 'Ideal Gas Reactor', 'IdealGasReactor', [40 40 150 110]);
    addReactor(lib, 'Reservoir', 'Reservoir', [220 40 330 110]);
    addConnector(lib, 'Mass Flow Controller', 'MassFlowController', [40 180 150 250]);
    addConnector(lib, 'Valve', 'Valve', [220 180 330 250]);
    addConnector(lib, 'Wall', 'Wall', [400 180 510 250]);

    set_param(lib, 'EnableLBRepository', 'on');
    save_system(lib, fullfile(here, [lib '.slx']));
    close_system(lib);
end

function blk = addSFunction(lib, name, pos)
    % The S-function name and its parameter string (which refers to mask
    % variables) are set together once the mask exists; see setSFunction.
    blk = [lib '/' name];
    add_block('simulink/User-Defined Functions/Level-2 MATLAB S-Function', blk, ...
              'Position', pos);
end

function setSFunction(blk, fcn, params)
    set_param(blk, 'FunctionName', fcn, 'Parameters', params);
end

function addReactor(lib, name, kind, pos)
    isReactor = strcmp(kind, 'IdealGasReactor');
    if isReactor
        params = "'IdealGasReactor',mech,phase,T_init,P_init,X_init,volume,outputs,equil,sampleTime";
    else
        params = "'Reservoir',mech,phase,T_init,P_init,X_init,1,outputs,0,sampleTime";
    end
    blk = addSFunction(lib, name, pos);

    m = Simulink.Mask.create(blk);
    m.Type = "Cantera " + name;
    if isReactor
        m.Description = ['Ideal gas reactor with variable composition and energy ' ...
                         'equation. Output: [T; P; Y of the listed species].'];
    else
        m.Description = ['Reservoir with fixed state; the source or sink of ' ...
                         'flow devices and walls. Output: [T; P; Y of the listed species].'];
    end
    m.addParameter('Name', 'mech', 'Prompt', 'Mechanism file', ...
                   'Type', 'edit', 'Value', 'h2o2.yaml', 'Evaluate', 'off');
    m.addParameter('Name', 'phase', 'Prompt', 'Phase name (blank for the first phase)', ...
                   'Type', 'edit', 'Value', '', 'Evaluate', 'off');
    m.addParameter('Name', 'T_init', 'Prompt', 'Temperature [K]', ...
                   'Type', 'edit', 'Value', '300');
    m.addParameter('Name', 'P_init', 'Prompt', 'Pressure [Pa]', ...
                   'Type', 'edit', 'Value', '101325');
    m.addParameter('Name', 'X_init', 'Prompt', 'Mole fractions', ...
                   'Type', 'edit', 'Value', 'O2:1, N2:3.76', 'Evaluate', 'off');
    if isReactor
        m.addParameter('Name', 'volume', 'Prompt', 'Volume [m^3]', ...
                       'Type', 'edit', 'Value', '1e-3');
        m.addParameter('Name', 'equil', 'Prompt', ...
                       'Start from equilibrium at constant H and P', ...
                       'Type', 'checkbox', 'Value', 'off');
    end
    m.addParameter('Name', 'outputs', 'Prompt', 'Output mass fractions of (space-separated)', ...
                   'Type', 'edit', 'Value', '', 'Evaluate', 'off');
    m.addParameter('Name', 'sampleTime', 'Prompt', 'Sample time [s]', ...
                   'Type', 'edit', 'Value', '0.1');
    label = strrep(name, ' ', '\n');
    m.Display = sprintf("disp('%s'); port_label('output', 1, 'state');", label);
    setSFunction(blk, 'ctsl_reactor', params);
end

function addConnector(lib, name, kind, pos)
    switch kind
        case 'Wall'
            params = "'Wall',[area U],sampleTime";
            ports = "port_label('input', 1, 'left'); port_label('input', 2, 'right'); " + ...
                    "port_label('output', 1, 'Q');";
            desc = ['Heat-conducting wall between two reactors. Wire ports 1 and 2 ' ...
                    'from the left and right reactor blocks. Output: heat rate [W] ' ...
                    'from left to right.'];
        case 'MassFlowController'
            params = "'MassFlowController',0,sampleTime";
            ports = "port_label('input', 1, 'up'); port_label('input', 2, 'down'); " + ...
                    "port_label('input', 3, 'mdot'); port_label('output', 1, 'mdot');";
            desc = ['Mass flow controller. Wire ports 1 and 2 from the upstream and ' ...
                    'downstream reactor blocks; port 3 is the mass flow rate setpoint ' ...
                    '[kg/s], held over each sample. Output: mass flow rate [kg/s].'];
        case 'Valve'
            params = "'Valve',0,sampleTime";
            ports = "port_label('input', 1, 'up'); port_label('input', 2, 'down'); " + ...
                    "port_label('input', 3, 'K'); port_label('output', 1, 'mdot');";
            desc = ['Valve with mdot = K (P_up - P_down). Wire ports 1 and 2 from the ' ...
                    'upstream and downstream reactor blocks; port 3 is the valve ' ...
                    'coefficient K [kg/s/Pa], held over each sample. ' ...
                    'Output: mass flow rate [kg/s].'];
    end
    blk = addSFunction(lib, name, pos);

    m = Simulink.Mask.create(blk);
    m.Type = "Cantera " + name;
    m.Description = desc;
    if strcmp(kind, 'Wall')
        m.addParameter('Name', 'area', 'Prompt', 'Area [m^2]', ...
                       'Type', 'edit', 'Value', '1');
        m.addParameter('Name', 'U', 'Prompt', 'Heat transfer coefficient [W/m^2/K]', ...
                       'Type', 'edit', 'Value', '0');
    end
    m.addParameter('Name', 'sampleTime', 'Prompt', 'Sample time [s]', ...
                   'Type', 'edit', 'Value', '0.1');
    label = strrep(name, ' ', '\n');
    m.Display = sprintf("disp('%s'); ", label) + ports;
    setSFunction(blk, 'ctsl_connector', params);
end
