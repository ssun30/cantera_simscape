function call_overhead(mode)
    % Time one Cantera getter call and one short ReactorNet.advance call in
    % the given execution mode ('inprocess' or 'outofprocess'). Run each mode
    % in a fresh MATLAB session: the mode cannot be switched after loading.
    arguments
        mode (1,1) string = "inprocess"
    end
    addpath(fullfile(fileparts(mfilename('fullpath')), '..'));
    ctsl_setup(mode);
    gas = ct.Solution('h2o2.yaml', 'ohmech');
    gas.TPX = {770, 8000, 'H2:2, O2:1'};
    r = ct.zeroD.IdealGasReactor(gas);
    r.V = 1e-5;
    net = ct.zeroD.ReactorNet({r});
    x = r.T;  %#ok<NASGU> warm up
    N = 500;
    tic;
    for i = 1:N
        x = r.T;
    end
    tGet = toc / N;
    N = 200;
    tic;
    for i = 1:N
        net.advance(i * 1e-4);
    end
    tAdv = toc / N;
    fprintf('%s: reactor.T getter %.3g ms/call, short advance %.3g ms/call\n', ...
            mode, 1e3 * tGet, 1e3 * tAdv);
end
