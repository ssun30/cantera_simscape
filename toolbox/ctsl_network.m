function net = ctsl_network(action, h)
    % Registry of CtslNetwork objects, one per model.
    %   ctsl_network('get', h)    -> network of the model containing block h
    %   ctsl_network('reset', h)  -> fresh network (called from Start)
    %   ctsl_network('clear', h)  -> delete the model's network (Terminate)
    persistent nets
    if isempty(nets)
        nets = containers.Map();
    end
    model = bdroot(getfullname(h));
    switch action
        case 'get'
            net = nets(model);
        case 'reset'
            % Start runs for every block; only the first one of a run
            % replaces a network left over from a previous run.
            if ~isKey(nets, model) || nets(model).Built
                nets(model) = CtslNetwork();
            end
            net = nets(model);
        case 'clear'
            net = [];
            if isKey(nets, model)
                delete(nets(model));
                remove(nets, model);
            end
    end
end
