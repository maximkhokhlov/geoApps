function cleanGpxSpoofedTracks(gpxFile, spoofedPolygons, outputFile, defaultLocation_latlon)
% cleanGpxSpoofedTracks - Clean GPS track points that fall inside spoofed polygons.
%
%   cleanGpxSpoofedTracks(gpxFile, spoofedPolygons, outputFile, defaultLocation)
%
%   INPUTS:
%     gpxFile          - Path to input GPX file (Garmin format).
%     spoofedPolygons  - Cell array of Nx2 matrices, each [lat, lon] defining
%                        a closed polygon boundary of a spoofed region.
%     outputFile       - Path to output cleaned GPX file.
%     defaultLocation  - (Optional) 1x2 vector [lat, lon] used when the first
%                        track point is inside a spoofed polygon and has metrics.
%                        Default: [0, 0].
%
%   BEHAVIOR:
%     - Spoofed points WITH additional metrics (ele, time, hr, cad, extensions,
%       etc.) have their lat/lon replaced with the last known good coordinate.
%     - Spoofed points with NO additional data beyond lat/lon are REMOVED
%       entirely from the track.
%     - EXCEPTION: The last point in each track segment is always KEPT
%       (relocated to the last known good position), even if it has no
%       metrics, to preserve the track endpoint.
%     - If the very first point is spoofed and has metrics (or is also the
%       last point), defaultLocation is used.
%     - works better with tracks stored in separate files. However, can
%       with multiple tracks in one file
%   EXAMPLE:
%     poly1 = [32.05 34.75; 32.05 34.80; 32.10 34.80; 32.10 34.75; 32.05 34.75];
%     poly2 = [31.90 34.60; 31.90 34.65; 31.95 34.65; 31.95 34.60; 31.90 34.60];
%     cleanGpxSpoofedTracks('activity.gpx', {poly1, poly2}, 'activity_clean.gpx');

    if nargin < 4 || isempty(defaultLocation_latlon)
        defaultLocation_latlon = [0, 0];
    end

    % --- Read the entire GPX file as text ---
    gpxText = fileread(gpxFile);

    % --- Parse all <trk> blocks ---
    trkPattern = '<trk>(.*?)</trk>';
    trkTokens = regexp(gpxText, trkPattern, 'tokens', 'dotall');

    if isempty(trkTokens)
        warning('cleanGpxSpoofedTracks:noTracks', 'No <trk> elements found in %s.', gpxFile);
        copyfile(gpxFile, outputFile);
        return;
    end

    cleanedGpxText = gpxText;

    totalCleaned  = 0;
    totalRemoved  = 0;
    totalPoints   = 0;

    maxlat = -inf;
    maxlon = -inf;
    minlat = inf;
    minlon = inf;

    noTracks = numel(trkTokens);

    for trkIdx = 1:noTracks
        % extract the track block
        trkBlock = trkTokens{trkIdx}{1};

        % extract name and extensions block.
        name_ext_trk_block = regexp(trkBlock, '<name>(.*?)</extensions>', "match");
        name_ext_trk_block_orig = name_ext_trk_block{1};
        

        % extract name of the track
        trk_name = regexp(name_ext_trk_block_orig, "<name>(.*)</name>", "tokens","once");

        if noTracks > 1 % print info only if more than 1 track
            fprintf("Track %d/%d - %s\n", trkIdx, noTracks, trk_name{1})
        end

        % Parse all <trkseg> blocks within this track
        segPattern = '<trkseg>(.*?)</trkseg>';
        segTokens = regexp(trkBlock, segPattern, 'tokens', 'dotall');

        trk_total_distance = 0;

        for segIdx = 1:numel(segTokens)
            segBlock = segTokens{segIdx}{1};

            % Parse all <trkpt> elements (preserving full element text)
            trkptPattern = '<trkpt\s[^>]*>.*?</trkpt>';
            trkptMatches = regexp(segBlock, trkptPattern, 'match', 'dotall');

            if isempty(trkptMatches)
                continue;
            end

            % Extract lat/lon from each trkpt
            latPattern = 'lat="([^"]+)"';
            lonPattern = 'lon="([^"]+)"';

            nPts = numel(trkptMatches);
            lats = zeros(nPts, 1);
            lons = zeros(nPts, 1);

            for k = 1:nPts
                latTok = regexp(trkptMatches{k}, latPattern, 'tokens', 'once');
                lonTok = regexp(trkptMatches{k}, lonPattern, 'tokens', 'once');
                if ~isempty(latTok) && ~isempty(lonTok)
                    lats(k) = str2double(latTok{1});
                    lons(k) = str2double(lonTok{1});
                end
            end

            % Determine which points are inside any spoofed polygon
            isSpoofed = false(nPts, 1);
            for p = 1:numel(spoofedPolygons)
                polyCoords = spoofedPolygons{p};
                polyLat = polyCoords(:, 1);
                polyLon = polyCoords(:, 2);
                isSpoofed = isSpoofed | inpolygon(lats, lons, polyLat, polyLon);
            end

            % Determine which spoofed points carry additional metrics
            hasMetrics = true(nPts, 1);
            for k = find(isSpoofed)' % go over only spoofed points
                hasMetrics(k) = trkptHasMetrics(trkptMatches{k});
            end

           

            % find first good location
            first_good_location_idx = find(~isSpoofed,1);
            if ~isempty(first_good_location_idx)
                lastGoodLat = lats(first_good_location_idx);
                lastGoodLon = lons(first_good_location_idx);
            else % no good locations; assign default location
                lastGoodLat = defaultLocation_latlon(1);
                lastGoodLon = defaultLocation_latlon(2);
            end

            % Process spoofed points
            for k = 1:nPts
                totalPoints = totalPoints + 1;
                if isSpoofed(k)
                    if hasMetrics(k) || (k==1) || (k==nPts)
                        % Keep this point: it either has metrics worth
                        % preserving, or it is the last point in the
                        % segment (must be retained as the track endpoint).
                        % Replace lat/lon with last known good position.
                        newTrkpt = regexprep(trkptMatches{k}, ...
                            'lat="[^"]*"', sprintf('lat="%.8f"', lastGoodLat));
                        newTrkpt = regexprep(newTrkpt, ...
                            'lon="[^"]*"', sprintf('lon="%.8f"', lastGoodLon));

                        cleanedGpxText = strrep(cleanedGpxText, ...
                            trkptMatches{k}, newTrkpt);
                        totalCleaned = totalCleaned + 1;
                    else
                        % No useful data beyond spoofed coordinates and not
                        % the last point — remove the entire trkpt element
                        removePattern = ['\s*' regexptranslate('escape', trkptMatches{k})];
                        cleanedGpxText = regexprep(cleanedGpxText, removePattern, '', 'once');
                        totalRemoved = totalRemoved + 1;
                    end
                else
                    % Update last known good position
                    lastGoodLat = lats(k);
                    lastGoodLon = lons(k);
                end
            end
        

            lats_not_spoofed = lats(~isSpoofed);
            lons_not_spoofed = lons(~isSpoofed);

            % Calculate min max bounds of the segment and update the global
            % min max lat lons
            seg_minlat = min(lats_not_spoofed);
            seg_maxlat = max(lats_not_spoofed);
            seg_minlon = min(lons_not_spoofed);
            seg_maxlon = max(lons_not_spoofed);

            minlat = min([minlat seg_minlat]);
            maxlat = max([maxlat seg_maxlat]);
            minlon = min([minlon seg_minlon]);
            maxlon = max([maxlon seg_maxlon]);


            % calculate segment distance
            trk_total_distance = trk_total_distance ...
            + sum(geodistance(  [lats_not_spoofed(1:end-1) lons_not_spoofed(1:end-1)],...
                                [lats_not_spoofed(2:end)   lons_not_spoofed(2:end)]));
        end

        % update track total distance and name
        name_ext_trk_block_mod = name_ext_trk_block_orig;
        name_ext_trk_block_mod = regexprep(name_ext_trk_block_mod, "<name>.*</name>", sprintf("<name>%s - spoofcleaned</name>", trk_name{1}));
        name_ext_trk_block_mod = regexprep(name_ext_trk_block_mod,"<gpxtrkx:Distance>.*</gpxtrkx:Distance>", sprintf("<gpxtrkx:Distance>%.3f</gpxtrkx:Distance>", trk_total_distance));
        cleanedGpxText = strrep(cleanedGpxText, name_ext_trk_block_orig, name_ext_trk_block_mod);
    end

    % Update metadata
    metadataTokens = regexp(gpxText,'<metadata>(.*?)</metadata>', 'match');
    if ~isempty(metadataTokens)
        metadata_old = metadataTokens{1};
        metadata_new = metadata_old;
        metadata_new = regexprep(metadata_new, 'minlat="[^"]*"', sprintf('minlat="%.14f"', minlat));
        metadata_new = regexprep(metadata_new, 'maxlat="[^"]*"', sprintf('maxlat="%.14f"', maxlat));
        metadata_new = regexprep(metadata_new, 'minlon="[^"]*"', sprintf('minlon="%.14f"', minlon));
        metadata_new = regexprep(metadata_new, 'maxlon="[^"]*"', sprintf('maxlon="%.14f"', maxlon));
        
        cleanedGpxText = strrep(cleanedGpxText, metadata_old, metadata_new);
    end


    % --- Write cleaned GPX ---
    fid = fopen(outputFile, 'w', 'n', 'UTF-8');
    if fid == -1
        error('cleanGpxSpoofedTracks:fileWrite', 'Cannot open output file: %s', outputFile);
    end
    fwrite(fid, cleanedGpxText, 'char');
    fclose(fid);

    fprintf(['Processed %d track points across %d track(s):\n' ...
             '  Relocated (had metrics or first/last point): %d\n' ...
             '  Removed   (no metrics, not first/last):      %d\n' ...
             'Output: %s\n'], ...
        totalPoints, numel(trkTokens), totalCleaned, totalRemoved, outputFile);
end

function hasData = trkptHasMetrics(trkptXml)
% trkptHasMetrics - Determine if a <trkpt> element contains any child elements
%   beyond the lat/lon attributes (e.g., <ele>, <time>, <extensions>, <hdop>,
%   <speed>, <sat>, or any Garmin extension like heart rate, cadence, etc.).
%
%   A trkpt that is essentially:
%       <trkpt lat="..." lon="..."></trkpt>
%   or  <trkpt lat="..." lon="..."/>
%   is considered to have NO metrics.
%
%   Any child XML element (tag) inside the trkpt body means it HAS metrics.

    % Extract content between opening <trkpt ...> and closing </trkpt>
    bodyToken = regexp(trkptXml, '<trkpt\s[^>]*>(.*?)</trkpt>', 'tokens', 'once', 'dotall');

    if isempty(bodyToken)
        % Self-closing tag: <trkpt lat="..." lon="..."/>
        hasData = false;
        return;
    end

    body = strtrim(bodyToken{1});

    if isempty(body)
        hasData = false;
        return;
    end

    % Check if the body contains any XML child element (any tag)
    hasData = ~isempty(regexp(body, '<(extensions)', 'once'));
end