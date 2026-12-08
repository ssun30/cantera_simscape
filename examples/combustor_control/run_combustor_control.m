function run_combustor_control()
    % Hydrogen/air well-stirred combustor whose temperature is held by a
    % discrete PI controller that trims the fuel mass flow controller.
    %
    %   Air  --MFC (air, step disturbance)--+
    %                                        +--> Combustor --Valve--> Exhaust
    %   Fuel --MFC (fuel, PI output) -------+
    %
    % Setpoint: 1500 K, raised to 1600 K at t = 1.5 s. Air flow rises 20 %
    % at t = 3 s. The same model is run open loop (PI gains set to zero, so
    % the fuel flow stays at its initial value) for comparison.
    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, '..', '..'));
    ctsl_setup();

    mdotAir = 1e-3;                       % kg/s
    phi0 = 0.43;
    mdotFuel0 = phi0 * 0.0294 * mdotAir;  % stoichiometric H2/air mass ratio 0.0294
    % Plant: dT/dmdot_fuel ~ 9e7 K/(kg/s), residence time ~ 0.2 s.
    % IMC tuning with a 0.2 s closed-loop time constant.
    Kplant = 9e7;  tau = 0.2;  lambda = 0.2;
    vars = struct('Ts', 0.01, 'mdotAir', mdotAir, 'mdotFuel0', mdotFuel0, ...
                  'mdotFuelMax', 5e-5, 'Kp', tau / (Kplant * lambda), ...
                  'Ki', 1 / (Kplant * lambda));

    mdl = 'ctsl_combustor_control';
    if bdIsLoaded(mdl), close_system(mdl, 0); end
    if isfile(fullfile(here, [mdl '.slx'])), delete(fullfile(here, [mdl '.slx'])); end
    new_system(mdl);
    mws = get_param(mdl, 'ModelWorkspace');
    for f = string(fieldnames(vars))'
        assignin(mws, f, vars.(f));
    end
    build_model(mdl);

    for loop = ["closed", "open"]
        if loop == "open"
            assignin(mws, 'Kp', 0);  assignin(mws, 'Ki', 0);
        end
        tic;
        out = sim(mdl, 'StopTime', '5');
        tSim = toc;
        t = out.tout;  T = out.T_out;  Tset = out.Tset_out;  u = out.fuel_out;
        at = @(x, tq) x(find(t >= tq - 1e-9, 1));
        fprintf(['%-6s loop (%.1f s): T(0)=%.0f  T(1.45)=%.0f (set %.0f)  ' ...
                 'T(2.95)=%.0f (set %.0f)  min T after air step=%.0f  T(5)=%.0f K  ' ...
                 'fuel %.3g -> %.3g kg/s\n'], ...
                loop, tSim, T(1), at(T, 1.45), at(Tset, 1.45), at(T, 2.95), ...
                at(Tset, 2.95), min(T(t > 3)), T(end), u(1), u(end));
    end
    assignin(mws, 'Kp', vars.Kp);  assignin(mws, 'Ki', vars.Ki);
    save_system(mdl, fullfile(here, [mdl '.slx']));
    close_system(mdl, 0);
end

function build_model(mdl)
    set_param(mdl, 'Solver', 'FixedStepDiscrete', 'FixedStep', 'Ts', ...
              'ReturnWorkspaceOutputs', 'on');
    base = {'mech', 'h2o2.yaml', 'phase', 'ohmech', 'T_init', '300', ...
            'P_init', '101325', 'sampleTime', 'Ts'};
    add_block('cantera_lib/Reservoir', [mdl '/Air'], ...
              'Position', [40 40 130 100], base{:}, 'X_init', 'O2:1, N2:3.76');
    add_block('cantera_lib/Reservoir', [mdl '/Fuel'], ...
              'Position', [40 200 130 260], base{:}, 'X_init', 'H2:1');
    add_block('cantera_lib/Ideal Gas Reactor', [mdl '/Combustor'], ...
              'Position', [460 110 550 170], base{:}, ...
              'X_init', 'H2:0.86, O2:1, N2:3.76', 'volume', '1e-3', 'equil', 'on');
    add_block('cantera_lib/Reservoir', [mdl '/Exhaust'], ...
              'Position', [820 110 910 170], base{:}, 'X_init', 'O2:1, N2:3.76');
    add_block('cantera_lib/Mass Flow Controller', [mdl '/Air MFC'], ...
              'Position', [260 30 350 110], 'sampleTime', 'Ts');
    add_block('cantera_lib/Mass Flow Controller', [mdl '/Fuel MFC'], ...
              'Position', [260 190 350 270], 'sampleTime', 'Ts');
    add_block('cantera_lib/Valve', [mdl '/Valve'], ...
              'Position', [660 100 750 180], 'sampleTime', 'Ts');

    add_block('simulink/Sources/Step', [mdl '/Air flow'], ...
              'Position', [160 130 200 160], 'Time', '3', 'Before', 'mdotAir', ...
              'After', '1.2*mdotAir', 'SampleTime', 'Ts');
    add_block('simulink/Sources/Constant', [mdl '/Valve coeff'], ...
              'Position', [560 200 620 230], 'Value', '1e-6', 'SampleTime', 'Ts');
    add_block('simulink/Sources/Step', [mdl '/T setpoint'], ...
              'Position', [460 330 500 360], 'Time', '1.5', 'Before', '1500', ...
              'After', '1600', 'SampleTime', 'Ts');
    add_block('simulink/Signal Routing/Demux', [mdl '/Demux'], ...
              'Position', [600 260 605 320], 'Outputs', '2');
    add_block('simulink/Math Operations/Sum', [mdl '/Error'], ...
              'Position', [560 330 580 350], 'Inputs', '+-');
    add_block('simulink/Discrete/Discrete PID Controller', [mdl '/PI'], ...
              'Position', [400 320 470 360], 'Controller', 'PI', ...
              'P', 'Kp', 'I', 'Ki', 'SampleTime', 'Ts', ...
              'InitialConditionForIntegrator', 'mdotFuel0', ...
              'LimitOutput', 'on', 'UpperSaturationLimit', 'mdotFuelMax', ...
              'LowerSaturationLimit', '0', 'AntiWindupMode', 'clamping');
    add_block('simulink/Sinks/Terminator', [mdl '/P term'], 'Position', [660 300 680 320]);
    log = @(name, var, pos) add_block('simulink/Sinks/To Workspace', [mdl '/' name], ...
        'Position', pos, 'VariableName', var, 'SaveFormat', 'Array');
    log('T log', 'T_out', [700 250 760 270]);
    log('Tset log', 'Tset_out', [560 400 620 420]);
    log('fuel log', 'fuel_out', [260 330 320 350]);
    add_block('simulink/Signal Routing/Mux', [mdl '/Mux'], ...
              'Position', [780 330 785 380], 'Inputs', '2');
    add_block('simulink/Sinks/Scope', [mdl '/T and setpoint'], ...
              'Position', [820 340 850 370]);

    L = @(a, b) add_line(mdl, a, b, 'autorouting', 'smart');
    L('Air/1', 'Air MFC/1');    L('Combustor/1', 'Air MFC/2');   L('Air flow/1', 'Air MFC/3');
    L('Fuel/1', 'Fuel MFC/1');  L('Combustor/1', 'Fuel MFC/2');  L('PI/1', 'Fuel MFC/3');
    L('Combustor/1', 'Valve/1'); L('Exhaust/1', 'Valve/2');      L('Valve coeff/1', 'Valve/3');
    L('Combustor/1', 'Demux/1');
    L('T setpoint/1', 'Error/1'); L('Demux/1', 'Error/2');       L('Error/1', 'PI/1');
    L('Demux/2', 'P term/1');
    L('Demux/1', 'T log/1');    L('T setpoint/1', 'Tset log/1'); L('PI/1', 'fuel log/1');
    L('Demux/1', 'Mux/1');      L('T setpoint/1', 'Mux/2');      L('Mux/1', 'T and setpoint/1');
    for b = ["Air MFC", "Fuel MFC", "Valve"]
        add_block('simulink/Sinks/Terminator', char(mdl + "/" + b + " term"), ...
                  'Position', get_param(char(mdl + "/" + b), 'Position') + [110 30 40 -30]);
        L(char(b + "/1"), char(b + " term/1"));
    end
end
