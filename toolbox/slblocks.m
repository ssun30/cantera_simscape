function blkStruct = slblocks
    % Register cantera_lib in the Simulink Library Browser.
    Browser.Library = 'cantera_lib';
    Browser.Name = 'Cantera';
    blkStruct.Browser = Browser;
end
