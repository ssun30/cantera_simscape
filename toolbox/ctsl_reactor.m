function ctsl_reactor(block)
    % Level-2 MATLAB S-function: Cantera reactor or reservoir.
    % Dialog parameters:
    %   1 kind  'IdealGasReactor' | 'Reservoir'
    %   2 mech  3 phase  4 T [K]  5 P [Pa]  6 X  7 V [m^3]
    %   8 species to output (space-separated string)
    %   9 equilibrate the initial state at constant H and P (0 or 1)
    %   10 sample time [s]
    % Output: [T; P; Y(species)]
    setup(block);
end

function setup(block)
    block.NumDialogPrms = 10;
    block.NumInputPorts = 0;
    block.NumOutputPorts = 1;
    block.OutputPort(1).Dimensions = 2 + numel(outputSpecies(block));
    block.OutputPort(1).DatatypeID = 0;
    block.OutputPort(1).Complexity = 'Real';
    block.OutputPort(1).SamplingMode = 'Sample';
    block.SampleTimes = [block.DialogPrm(10).Data 0];
    block.SimStateCompliance = 'DefaultSimState';
    block.RegBlockMethod('Start', @Start);
    block.RegBlockMethod('Outputs', @Outputs);
    block.RegBlockMethod('Terminate', @Terminate);
end

function Start(block)
    p = @(i) block.DialogPrm(i).Data;
    spec = struct('role', 'reactor', 'kind', p(1), 'mech', p(2), 'phase', p(3), ...
                  'T', p(4), 'P', p(5), 'X', p(6), 'V', p(7), ...
                  'equilibrate', logical(p(9)), 'Ts', p(10));
    net = ctsl_network('reset', block.BlockHandle);
    net.register(block.BlockHandle, spec);
end

function Outputs(block)
    net = ctsl_network('get', block.BlockHandle);
    net.advance(block.CurrentTime);
    r = net.object(block.BlockHandle);
    species = outputSpecies(block);
    y = zeros(numel(species), 1);
    for k = 1:numel(species)
        y(k) = r.massFraction(species{k});
    end
    block.OutputPort(1).Data = [r.T; r.P; y];
end

function Terminate(block)
    ctsl_network('clear', block.BlockHandle);
end

function s = outputSpecies(block)
    s = strsplit(strtrim(block.DialogPrm(8).Data));
    s = s(~cellfun(@isempty, s));
end
