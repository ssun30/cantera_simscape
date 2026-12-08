function run_periodic_cstr()
    % Build samples/matlab/periodic_cstr.m from cantera_lib blocks, simulate
    % it with a constant and with a stepped MFC setpoint, and compare each
    % run with the same network driven by a plain ct.zeroD script.
    here = fileparts(mfilename('fullpath'));
    addpath(fullfile(here, '..', '..'));
    ctsl_setup();

    P0 = 60.0 * 133.3;
    gas = ct.Solution('h2o2.yaml', 'ohmech');
    gas.TPX = {300, P0, 'H2:2, O2:1'};
    vdot = 1.25e-6 / 60 * ((ct.OneAtm / P0) * (300 / 273.15));
    mdot0 = gas.massDensity * vdot;
    clear gas
    Ts = 0.1;  tEnd = 300;  tStep = 150.05;

    mdl = 'ctsl_periodic_cstr';
    if bdIsLoaded(mdl), close_system(mdl, 0); end
    if isfile(fullfile(here, [mdl '.slx'])), delete(fullfile(here, [mdl '.slx'])); end
    new_system(mdl);
    mws = get_param(mdl, 'ModelWorkspace');
    assignin(mws, 'P0', P0);  assignin(mws, 'Ts', Ts);
    assignin(mws, 'mdot0', mdot0);  assignin(mws, 'mdotAfter', mdot0);
    build_model(mdl);

    for scenario = ["constant", "step"]
        mdotAfter = mdot0 * (1 + (scenario == "step"));
        assignin(mws, 'mdotAfter', mdotAfter);
        tic;
        out = sim(mdl, 'StopTime', num2str(tEnd));
        tSim = toc;
        y = out.cstr_out;  % [T P H2 O2 H2O] per sample
        tic;
        yRef = reference(P0, mdot0, mdotAfter, Ts, tEnd, tStep);
        tScript = toc;
        dT = max(abs(y(2:end, 1) - yRef(:, 1)));
        dY = max(abs(y(2:end, 5) - yRef(:, 4)));
        fprintf(['%-8s %d samples  Simulink %.2f s  script %.2f s  ' ...
                 'max|dT| %.3g K  max|dY_H2O| %.3g  T %.0f-%.0f K\n'], ...
                scenario, size(y, 1), tSim, tScript, dT, dY, min(y(:, 1)), max(y(:, 1)));
    end
    assignin(mws, 'mdotAfter', mdot0);
    save_system(mdl, fullfile(here, [mdl '.slx']));
    close_system(mdl, 0);
end

function build_model(mdl)
    set_param(mdl, 'Solver', 'FixedStepDiscrete', 'FixedStep', 'Ts', ...
              'ReturnWorkspaceOutputs', 'on');
    gas = {'mech', 'h2o2.yaml', 'phase', 'ohmech', 'P_init', 'P0', ...
           'X_init', 'H2:2, O2:1', 'sampleTime', 'Ts'};
    add_block('cantera_lib/Reservoir', [mdl '/Upstream'], ...
              'Position', [40 80 130 140], gas{:}, 'T_init', '300');
    add_block('cantera_lib/Ideal Gas Reactor', [mdl '/CSTR'], ...
              'Position', [440 80 530 140], gas{:}, 'T_init', '770', ...
              'volume', '1e-5', 'outputs', 'H2 O2 H2O');
    add_block('cantera_lib/Reservoir', [mdl '/Downstream'], ...
              'Position', [840 80 930 140], gas{:}, 'T_init', '770');
    add_block('cantera_lib/Reservoir', [mdl '/Environment'], ...
              'Position', [440 260 530 320], gas{:}, 'T_init', '770');
    add_block('cantera_lib/Mass Flow Controller', [mdl '/MFC'], ...
              'Position', [240 70 330 150], 'sampleTime', 'Ts');
    add_block('cantera_lib/Valve', [mdl '/Valve'], ...
              'Position', [640 70 730 150], 'sampleTime', 'Ts');
    add_block('cantera_lib/Wall', [mdl '/Wall'], ...
              'Position', [640 240 730 310], 'area', '1', 'U', '0.02', 'sampleTime', 'Ts');
    add_block('simulink/Sources/Step', [mdl '/MFC setpoint'], ...
              'Position', [140 170 180 200], 'Time', '150.05', ...
              'Before', 'mdot0', 'After', 'mdotAfter', 'SampleTime', 'Ts');
    add_block('simulink/Sources/Constant', [mdl '/Valve coeff'], ...
              'Position', [540 170 600 200], 'Value', '1e-9', 'SampleTime', 'Ts');
    add_block('simulink/Sinks/To Workspace', [mdl '/cstr_log'], ...
              'Position', [600 360 680 390], 'VariableName', 'cstr_out', 'SaveFormat', 'Array');
    L = @(a, b) add_line(mdl, a, b, 'autorouting', 'smart');
    L('Upstream/1', 'MFC/1');  L('CSTR/1', 'MFC/2');  L('MFC setpoint/1', 'MFC/3');
    L('CSTR/1', 'Valve/1');    L('Downstream/1', 'Valve/2');  L('Valve coeff/1', 'Valve/3');
    L('CSTR/1', 'Wall/1');     L('Environment/1', 'Wall/2');
    L('CSTR/1', 'cstr_log/1');
    add_block('simulink/Sinks/Terminator', [mdl '/mdot_term'], 'Position', [360 200 380 220]);
    L('MFC/1', 'mdot_term/1');
end

function y = reference(P0, mdot0, mdotAfter, Ts, tEnd, tStep)
    % Same network as samples/matlab/periodic_cstr.m, with the setpoint
    % change applied the way the Simulink blocks apply it.
    gas = ct.Solution('h2o2.yaml', 'ohmech');
    gas.TPX = {300, P0, 'H2:2, O2:1'};
    upstream = ct.zeroD.Reservoir(gas);
    gas.TP = {770, P0};
    cstr = ct.zeroD.IdealGasReactor(gas);
    cstr.V = 1e-5;
    env = ct.zeroD.Reservoir(gas);
    w = ct.zeroD.Wall(cstr, env);
    w.area = 1.0;  w.heatTransferCoeff = 0.02;
    mfc = ct.zeroD.MassFlowController(upstream, cstr);
    mfc.massFlowRate = mdot0;
    downstream = ct.zeroD.Reservoir(gas);
    v = ct.zeroD.Valve(cstr, downstream);
    v.valveCoeff = 1e-9;
    net = ct.zeroD.ReactorNet({cstr});
    nSteps = round(tEnd / Ts);
    y = zeros(nSteps, 4);
    for n = 1:nSteps
        t = n * Ts;
        net.advance(t);
        y(n, :) = [cstr.T, cstr.massFraction('H2'), cstr.massFraction('O2'), ...
                   cstr.massFraction('H2O')];
        if t >= tStep && mfc.deviceCoefficient ~= mdotAfter
            mfc.deviceCoefficient = mdotAfter;
            net.time = t;  % restart the integrator after the input change
        end
    end
end
