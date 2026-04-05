function polygons = extract_polygons_from_gpx(gpxFile)
% EXTRACT_POLYGONS_FROM_GPX  Extract polygon coordinates from a GPX file.
%
%   polygons = extract_polygons_from_gpx(gpxFile) reads the GPX file and
%   returns a cell array of Nx2 [lat, lon] matrices, one per track segment.
%
%   Each polygon is an Nx2 double array where column 1 is latitude and
%   column 2 is longitude. If the track segment is not already closed
%   (first point == last point), the first point is appended to close it.
%
%   INPUT:
%     gpxFile  - Path to the .gpx file (string or char array).
%
%   OUTPUT:
%     polygons - Cell array of Nx2 double matrices {poly1, poly2, ...}.
%
%   EXAMPLE:
%     polys = extract_polygons_from_gpx('lebanon.gpx');
%     poly1 = polys{1};
%     % poly1 = [33.7724  35.4060;
%     %          33.6246  35.5342;
%     %          ...
%     %          33.7724  35.4060];
%
%     % Use with a cleaning function:
%     cleanGpxSpoofedTracks('activity.gpx', polys, 'activity_clean.gpx');

    % --- Parse the GPX XML ---
    doc = xmlread(gpxFile);

    % Find all <trkseg> elements
    trksegs = doc.getElementsByTagName('trkseg');
    numSegs = trksegs.getLength();

    polygons = cell(1, numSegs);

    for s = 0 : numSegs - 1
        seg = trksegs.item(s);

        % Find all <trkpt> elements within this segment
        trkpts = seg.getElementsByTagName('trkpt');
        numPts = trkpts.getLength();

        coords = zeros(numPts, 2);

        for p = 0 : numPts - 1
            pt = trkpts.item(p);
            lat = str2double(char(pt.getAttribute('lat')));
            lon = str2double(char(pt.getAttribute('lon')));
            coords(p + 1, :) = [lat, lon];
        end

        % Close the polygon if not already closed
        if numPts > 0 && ~isequal(coords(1, :), coords(end, :))
            coords(end + 1, :) = coords(1, :); %#ok<AGROW>
        end

        polygons{s + 1} = coords;
    end
end