function ctsl_connector(block)
    % Level-2 MATLAB S-function: Cantera flow device or wall.
    % Input ports 1 and 2 are wired from the upstream (left) and downstream
    % (right) reactor blocks; only the wiring is used, not the signal values.
    % Flow devices have a third input: the device coefficient (mass flow rate
    % for an MFC, valve coefficient for a valve), held over each sample.
    % Dialog parameters:
    %   1 kind 'MassFlowController' | 'Valve' | 'Wall'
    %   2 coefficient (initial; flow devices) or [area U] (wall)
    %   3 sample time
    % Output: mass flow rate [kg/s] or heat rate [W]
    setup(block);
end

function setup(block)
    block.NumDialogPrms = 3;
    isWall = strcmp(block.DialogPrm(1).Data, 'Wall');
    block.NumInputPorts = 3 - isWall;
    block.NumOutputPorts = 1;
    for i = 1:block.NumInputPorts
        block.InputPort(i).DirectFeedthrough = false;
        block.InputPort(i).DatatypeID = 0;
        block.InputPort(i).Complexity = 'Real';
        block.InputPort(i).SamplingMode = 'Sample';
    end
    block.InputPort(1).Dimensions = -1;
    block.InputPort(2).Dimensions = -1;
    if ~isWall
        block.InputPort(3).Dimensions = 1;
    end
    block.OutputPort(1).Dimensions = 1;
    block.OutputPort(1).DatatypeID = 0;
    block.OutputPort(1).Complexity = 'Real';
    block.OutputPort(1).SamplingMode = 'Sample';
    block.SampleTimes = [block.DialogPrm(3).Data 0];
    block.SimStateCompliance = 'DefaultSimState';
    block.RegBlockMethod('SetInputPortDimensions', @SetInpPortDims);
    block.RegBlockMethod('Start', @Start);
    block.RegBlockMethod('Outputs', @Outputs);
    block.RegBlockMethod('Update', @Update);
    block.RegBlockMethod('Terminate', @Terminate);
end

function SetInpPortDims(block, idx, di)
    block.InputPort(idx).Dimensions = di;
end

function Start(block)
    kind = block.DialogPrm(1).Data;
    c = block.DialogPrm(2).Data;
    Ts = block.DialogPrm(3).Data;
    if strcmp(kind, 'Wall')
        spec = struct('role', 'connector', 'kind', kind, 'area', c(1), 'U', c(2), ...
                      'Ts', Ts);
    else
        spec = struct('role', 'connector', 'kind', kind, 'coeff', c, 'Ts', Ts);
    end
    net = ctsl_network('reset', block.BlockHandle);
    net.register(block.BlockHandle, spec);
end

function Outputs(block)
    net = ctsl_network('get', block.BlockHandle);
    net.advance(block.CurrentTime);
    c = net.object(block.BlockHandle);
    if isa(c, 'ct.zeroD.Wall')
        block.OutputPort(1).Data = c.heatRate;
    elseif net.NumAdvance == 0
        % FlowDevice::massFlowRate is undefined until the network has
        % evaluated its right-hand side once.
        block.OutputPort(1).Data = NaN;
    else
        block.OutputPort(1).Data = c.massFlowRate;
    end
end

function Update(block)
    % Runs after every block's Outputs for this step, so the new coefficient
    % applies to the interval [t, t + Ts] regardless of block order.
    if block.NumInputPorts < 3
        return
    end
    net = ctsl_network('get', block.BlockHandle);
    c = net.object(block.BlockHandle);
    u = block.InputPort(3).Data;
    if u ~= c.deviceCoefficient
        c.deviceCoefficient = u;
        net.NeedsReinit = true;
    end
end

function Terminate(block)
    ctsl_network('clear', block.BlockHandle);
end
