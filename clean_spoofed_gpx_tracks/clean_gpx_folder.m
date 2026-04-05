default_position_latlon = [32.699279, 35.163057]; % Ramat Ishay

spoofed_gpx_fld = ".\spoofed_gpx_2";
clean_gpx_fld =  ".\clean_gpx_2";
srch_str = "*.gpx";
spoofed_areas_gpx_fpath = "spoofed_areas.gpx";


if ~isfolder(clean_gpx_fld), mkdir(clean_gpx_fld); end

polys = extract_polygons_from_gpx(spoofed_areas_gpx_fpath);


gpx_files = dir(fullfile(spoofed_gpx_fld, srch_str));

for idx_gf = 1:numel(gpx_files)
    fn = gpx_files(idx_gf).name;
    fp = gpx_files(idx_gf).folder;
    fprintf("Processing file: %s\n", fn);
    cleanGpxSpoofedTracks(fullfile(fp,fn), polys, fullfile(clean_gpx_fld, fn), default_position_latlon)
end