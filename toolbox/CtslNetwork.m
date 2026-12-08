classdef CtslNetwork < handle
    % One Cantera ReactorNet per Simulink model. Blocks register a spec in
    % their Start method; the network is built lazily on the first Outputs
    % call (after every block has registered) and advanced lazily, so the
    % first block to run at time t advances the whole network to t.

    properties
        Specs    % block handle -> spec struct
        Objects  % block handle -> ct.zeroD object
        Net = []
        Time = 0
        Built = false
        NumAdvance = 0
        NeedsReinit = false
    end

    methods
        function obj = CtslNetwork()
            obj.Specs = containers.Map('KeyType', 'double', 'ValueType', 'any');
            obj.Objects = containers.Map('KeyType', 'double', 'ValueType', 'any');
        end

        function register(obj, h, spec)
            obj.Specs(h) = spec;
        end

        function o = object(obj, h)
            o = obj.Objects(h);
        end

        function advance(obj, t)
            if ~obj.Built
                obj.build();
            end
            if t > obj.Time
                if obj.NeedsReinit
                    % CLib has no reactornet_reinitialize; setInitialTime
                    % sets the same flag.
                    obj.Net.time = obj.Time;
                    obj.NeedsReinit = false;
                end
                obj.Net.advance(t);
                obj.Time = t;
                obj.NumAdvance = obj.NumAdvance + 1;
            end
        end

        function build(obj)
            hs = cell2mat(keys(obj.Specs));
            roles = cellfun(@(h) obj.Specs(h).role, num2cell(hs), 'UniformOutput', false);
            Ts = cellfun(@(h) obj.Specs(h).Ts, num2cell(hs));
            if any(Ts ~= Ts(1))
                error('ctsl:sampleTime', ...
                      'All Cantera blocks in a model must use the same sample time.');
            end

            reactors = {};
            for h = hs(strcmp(roles, 'reactor'))
                s = obj.Specs(h);
                gas = ct.Solution(s.mech, s.phase);
                gas.TPX = {s.T, s.P, s.X};
                if s.equilibrate
                    gas.equilibrate('HP');
                end
                name = string(get_param(h, 'Name'));
                switch s.kind
                    case 'Reservoir'
                        r = ct.zeroD.Reservoir(gas, name);
                    case 'IdealGasReactor'
                        r = ct.zeroD.IdealGasReactor(gas, name);
                        r.V = s.V;
                        reactors{end+1} = r; %#ok<AGROW>
                    otherwise
                        error('ctsl:kind', 'Unknown reactor kind "%s"', s.kind);
                end
                obj.Objects(h) = r;
            end

            for h = hs(~strcmp(roles, 'reactor'))
                s = obj.Specs(h);
                [a, b] = obj.neighbors(h);
                name = string(get_param(h, 'Name'));
                switch s.kind
                    case 'MassFlowController'
                        c = ct.zeroD.MassFlowController(a, b, name);
                        c.deviceCoefficient = s.coeff;
                    case 'Valve'
                        c = ct.zeroD.Valve(a, b, name);
                        c.deviceCoefficient = s.coeff;
                    case 'Wall'
                        c = ct.zeroD.Wall(a, b, name);
                        c.area = s.area;
                        c.heatTransferCoeff = s.U;
                    otherwise
                        error('ctsl:kind', 'Unknown connector kind "%s"', s.kind);
                end
                obj.Objects(h) = c;
            end

            obj.Net = ct.zeroD.ReactorNet(reactors);
            obj.Built = true;
        end

        function [a, b] = neighbors(obj, h)
            % Reactor objects wired to input ports 1 and 2 of block h.
            pc = get_param(h, 'PortConnectivity');
            src = [pc(1).SrcBlock, pc(2).SrcBlock];
            if numel(src) ~= 2 || any(src < 0) || ~all(isKey(obj.Objects, num2cell(src)))
                error('ctsl:topology', ...
                      '%s: ports 1 and 2 must be wired directly to reactor blocks.', ...
                      getfullname(h));
            end
            a = obj.Objects(src(1));
            b = obj.Objects(src(2));
        end

        function delete(obj)
            obj.Net = [];
            if ~isempty(obj.Objects) && isvalid(obj.Objects)
                remove(obj.Objects, keys(obj.Objects));
            end
        end
    end
end
