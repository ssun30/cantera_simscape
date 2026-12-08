function reinit_after_input_change()
    % Plain ct.zeroD version of the periodic CSTR with the MFC flow doubled
    % at t = 150.1 s. Without restarting the integrator, CVODES fails shortly
    % after the change; setting ReactorNet.time (which calls setInitialTime
    % and so forces a reinitialization) avoids it.
    addpath(fullfile(fileparts(mfilename('fullpath')), '..'));
    ctsl_setup();
    for reinit = [false true]
        try
            [T, t] = run_case(reinit);
            fprintf('reinit=%d: ok, max T after the change %.0f K, final T %.1f K\n', ...
                    reinit, max(T(t > 150.1)), T(end));
        catch e
            fprintf('reinit=%d: failed: %s\n', reinit, ...
                    regexp(e.message, 'At t = [^,]*', 'match', 'once'));
        end
    end
end

function [T, tm] = run_case(reinit)
    P0 = 60.0 * 133.3;
    gas = ct.Solution('h2o2.yaml', 'ohmech');
    gas.TPX = {300, P0, 'H2:2, O2:1'};
    mdot0 = gas.massDensity * 1.25e-6 / 60 * ((ct.OneAtm / P0) * (300 / 273.15));
    upstream = ct.zeroD.Reservoir(gas);
    gas.TP = {770, P0};
    cstr = ct.zeroD.IdealGasReactor(gas);
    cstr.V = 1e-5;
    env = ct.zeroD.Reservoir(gas);
    w = ct.zeroD.Wall(cstr, env);
    w.area = 1.0;
    w.heatTransferCoeff = 0.02;
    mfc = ct.zeroD.MassFlowController(upstream, cstr);
    mfc.massFlowRate = mdot0;
    downstream = ct.zeroD.Reservoir(gas);
    v = ct.zeroD.Valve(cstr, downstream);
    v.valveCoeff = 1e-9;
    net = ct.zeroD.ReactorNet({cstr});
    tm = (1:3000)' * 0.1;
    T = zeros(size(tm));
    for n = 1:numel(tm)
        net.advance(tm(n));
        T(n) = cstr.T;
        if n == 1501
            mfc.deviceCoefficient = 2 * mdot0;
            if reinit
                net.time = tm(n);
            end
        end
    end
end
