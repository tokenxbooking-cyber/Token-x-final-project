INSERT INTO profiles (id, full_name, phone, email, role, city)
VALUES ('00000000-0000-0000-0000-000000000001', 'Manas Sharma', '+919876543210', 'manas@tokenx.app', 'customer', 'Raipur')
ON CONFLICT (id) DO NOTHING;

INSERT INTO profiles (id, full_name, phone, email, role, city)
VALUES ('00000000-0000-0000-0000-000000000002', 'Dr. Rajesh Verma', '+919123456789', 'drrajesh@tokenx.app', 'individual_provider', 'Raipur')
ON CONFLICT (id) DO NOTHING;

INSERT INTO providers (id, profile_id, business_name, category, services, fee, upi_id, is_open, is_business, latitude, longitude, city, address, is_active, is_verified, rating, queue_code, current_token, estimated_wait_minutes, tokens_available)
VALUES ('11111111-1111-1111-1111-111111111111','00000000-0000-0000-0000-000000000002','AIIMS Raipur','Hospital','[{"name":"OPD Consultation","fee":0},{"name":"Specialist Consult","fee":500}]',0,'aiims.raipur@upi',true,true,21.2231,81.6297,'Raipur','G.E. Road, Tatibandh, Raipur, Chhattisgarh 492099',true,true,4.8,'AR',47,35,true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO providers (id, profile_id, business_name, category, services, fee, upi_id, is_open, is_business, latitude, longitude, city, address, is_active, is_verified, rating, queue_code, current_token, estimated_wait_minutes, tokens_available)
VALUES ('22222222-2222-2222-2222-222222222222','00000000-0000-0000-0000-000000000002','Ram Krishna Care Hospital','Hospital','[{"name":"General Surgery","fee":1000},{"name":"Cardiology","fee":800}]',800,'rkcare@upi',true,true,21.2433,81.6503,'Raipur','Pachpedi Naka, Raipur, Chhattisgarh 492001',true,true,4.5,'RK',12,10,true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO providers (id, profile_id, business_name, category, services, fee, upi_id, is_open, is_business, latitude, longitude, city, address, is_active, is_verified, rating, queue_code, current_token, estimated_wait_minutes, tokens_available)
VALUES ('11111111-1111-1111-1111-111111111112','00000000-0000-0000-0000-000000000002','Dr. Rajesh Verma Clinic','Clinic','[{"name":"General Consultation","fee":500},{"name":"Follow-up Visit","fee":300}]',500,'drrajesh@upi',true,false,21.2614,81.6196,'Raipur','Shankar Nagar, Raipur, Chhattisgarh 492007',true,true,4.9,'DR',5,20,true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO providers (id, profile_id, business_name, category, services, fee, upi_id, is_open, is_business, latitude, longitude, city, address, is_active, is_verified, rating, queue_code, current_token, estimated_wait_minutes, tokens_available)
VALUES ('33333333-3333-3333-3333-333333333333','00000000-0000-0000-0000-000000000002','City Diagnostics Labs','Diagnostic Lab','[{"name":"Blood Test","fee":200},{"name":"X-Ray","fee":400}]',200,'citydiag@upi',true,true,21.2514,81.6470,'Raipur','Telibandha, Raipur, Chhattisgarh 492001',true,true,4.3,'CD',8,15,true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO providers (id, profile_id, business_name, category, services, fee, upi_id, is_open, is_business, latitude, longitude, city, address, is_active, is_verified, rating, queue_code, current_token, estimated_wait_minutes, tokens_available)
VALUES ('44444444-4444-4444-4444-444444444444','00000000-0000-0000-0000-000000000002','Shri Ram Electricals','Electrician','[{"name":"Wiring Repair","fee":300},{"name":"Fan Installation","fee":200}]',300,'shriramelectrical@upi',false,false,21.2556,81.6324,'Raipur','Mowa, Raipur, Chhattisgarh 492007',true,true,4.6,'SR',0,0,true)
ON CONFLICT (id) DO NOTHING;

INSERT INTO providers (id, profile_id, business_name, category, services, fee, upi_id, is_open, is_business, latitude, longitude, city, address, is_active, is_verified, rating, queue_code, current_token, estimated_wait_minutes, tokens_available)
VALUES ('55555555-5555-5555-5555-555555555555','00000000-0000-0000-0000-000000000002','Prasad Plumbing Services','Plumber','[{"name":"Pipe Repair","fee":250},{"name":"Tap Fix","fee":150}]',250,'prasadplumbing@upi',true,false,21.2389,81.6412,'Raipur','New Rajendra Nagar, Raipur, Chhattisgarh 492001',true,false,4.2,'PP',3,25,true)
ON CONFLICT (id) DO NOTHING;
