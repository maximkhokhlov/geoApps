function geo_dist_m = geodistance(p1_latlon, p2_latlon)
% calculates geo distance between two points in WGS84 format
% p1 = [lat1 lon1]
% p2 = [lat2 lon2]

%lat1, lat2, lon1, lon2 can be scalars or column vectors



% Earth's radius in meters
R = 6371000;

% Convert degrees to radians
dLat = deg2rad(p2_latlon(:,1) - p1_latlon(:,1));
dLon = deg2rad(p2_latlon(:,2) - p1_latlon(:,2));
lat1_rad = deg2rad(p1_latlon(:,1));
lat2_rad = deg2rad(p2_latlon(:,1));

% Haversine calculation
a = sin(dLat/2).^2 + cos(lat1_rad) .* cos(lat2_rad) .* sin(dLon/2).^2;
c = 2 * atan2(sqrt(a), sqrt(1-a));
geo_dist_m = R * c;

end