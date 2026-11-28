# TokenX Mobile App - Complete Build Prompt for Google AI Studio

## COMPREHENSIVE APP DEVELOPMENT PROMPT

Copy and paste this entire prompt into Google AI Studio to generate complete app specifications, architecture, and implementation guide.

---

## 🚀 CURRENT IMPLEMENTATION PROGRESS (UPDATED)

*Note: The actual implementation transitioned from the proposed React Native/Node.js stack to a **Flutter + Supabase** stack to accelerate MVP development while retaining the core real-time architecture.*

### ✅ PHASE 1-13 COMPLETED (FLUTTER MVP)

**1. Authentication & Security (Completed)**
- Supabase Auth integration (Email/Phone/Google/Apple).
- Implemented `kDevelopmentAuthBypass` for rapid local testing and instant role switching.
- Database Triggers securely auto-generate `profiles` for new sign-ups.

**2. Database Schema & Architecture (Completed)**
- Relational schema deployed on Supabase: `profiles`, `providers`, `services`, `bookings`, and `notifications`.
- Implemented robust SQL RPC Functions (e.g., `generate_token`) for atomic queue token generation.

**3. Provider Business Flow (Completed)**
- Fully functional Provider onboarding and profile setup.
- Providers can add services, set pricing, and open their digital queues.
- Dashboard (`BusinessQueueScreen`) tracks active tokens and lets providers manage queue state (Serving, Completed, Postponed).

**4. Customer Discovery & Booking (Completed)**
- Functional `SearchScreen` that fetches live providers.
- Integrated an MVP Map/Distance calculator (Haversine math) to compute relative distance to providers.
- Instant booking creation flow with atomic token fetching.
- Payment architecture hooked into the database (`payment_status: 'completed'`).

**5. Real-Time Live Queue (Completed)**
- Customers view a live token tracker (`LiveQueueTrackingScreen`) connected via Supabase Realtime Channels.
- Waiting list, estimated wait time, and queue position update *instantly* via WebSockets when the provider processes tokens.

**6. Notifications & History (Completed)**
- `NotificationRepository` tracks all queue updates.
- App displays a live stream of notifications to the customer whenever their token status changes.
- Complex join queries populate the `BookingHistoryScreen` so customers can view past visits, prices, and provider locations.

**7. Emergency Bypass Protocol (Completed)**
- `EmergencyRequestScreen` implemented to instantly bypass standard queue constraints.
- Securely assigns `token_number = 0` to prioritize critical care customers over standard traffic.

**8. Codebase Cleanup (Completed)**
- 64+ UI screens built and heavily polished.
- Codebase fully analyzed and migrated to latest Flutter 3.27 standards (cleared 337+ `.withOpacity` deprecation warnings to `.withValues`).

### ⏳ PENDING / FUTURE PHASES
- Native GPS integration (Geolocator) for precise map locations (currently mocked with static math).
- Real payment gateway integration (Stripe/Razorpay) to replace the MVP mock 'completed' status.
- Complex Provider Analytics (graphs and revenue charts).
- Advanced employee/branch management for multi-staff clinics or salons.

---


```
You are an expert mobile app architect and full-stack developer. Create a comprehensive 
specification document for building TokenX - a complete digital service booking platform 
with three user roles. Include technology stack, design system, all 41 screens, complete 
user flows, database schema, API specifications, and step-by-step implementation guide.

# TOKENX MOBILE APP - COMPLETE SPECIFICATION

## EXECUTIVE SUMMARY

TokenX is a multi-role digital service booking platform that eliminates physical waiting 
lines through digital token management. The app serves three user types: Customers (service 
seekers), Individual Service Providers (doctors, electricians, etc.), and Business Providers 
(companies managing multiple employees).

**Core Value Proposition**: Digital tokens replace physical queues, enabling real-time queue 
tracking, instant booking, and service provider management in one unified platform.

---

## PART 1: TECHNOLOGY STACK

### Frontend Stack
**Framework**: React Native with Expo SDK 54
- Cross-platform (iOS/Android) with single codebase
- Rapid development with hot reload
- OTA updates capability
- Large community and ecosystem

**UI Framework**: NativeWind (Tailwind CSS for React Native)
- Consistent styling across platforms
- Rapid component development
- Dark mode support
- Responsive design

**Navigation**: Expo Router
- File-based routing (similar to Next.js)
- Type-safe navigation
- Deep linking support
- Native performance

**State Management**:
- TanStack Query (React Query): Server state management, caching, background refetching
- React Context + useReducer: Local UI state (auth, preferences, theme)
- AsyncStorage: Persistent local storage for offline support

**API Communication**: tRPC (TypeScript RPC)
- End-to-end type safety
- Automatic code generation
- Zero-runtime overhead
- Minimal boilerplate

**Real-time Updates**: Socket.io
- WebSocket abstraction with fallback
- Room-based broadcasting
- Automatic reconnection
- Event-driven architecture

**Animations**: React Native Reanimated
- 60 FPS animations
- Gesture handling
- Worklet-based performance
- Native feel

**Maps & Location**:
- Expo Maps: Google Maps/Apple Maps integration
- Expo Location: Device location, geofencing, background tracking

**Media**: 
- Expo Image Picker: Photo/video selection
- Expo Camera: Photo capture, barcode scanning
- Expo Image: Image caching and optimization

**Notifications**: Expo Notifications
- Local and push notifications
- Scheduling capability
- Action buttons

**Authentication**: Expo SecureStore
- Secure token storage (device keychain/keystore)
- JWT token management
- Refresh token rotation

**Testing**: Vitest + React Native Testing Library
- Fast unit testing
- Component testing
- User interaction testing

### Backend Stack
**Runtime**: Node.js (LTS)
- JavaScript/TypeScript across full stack
- Fast, scalable, event-driven
- Large package ecosystem

**Framework**: Express.js
- Lightweight and flexible
- Middleware support
- REST endpoint handling
- WebSocket server integration

**API Layer**: tRPC
- Type-safe RPC procedures
- Automatic validation
- Real-time subscriptions
- Minimal API overhead

**Database**: PostgreSQL
- Relational data model
- ACID compliance
- Complex queries
- Excellent performance

**ORM**: Drizzle ORM
- Type-safe SQL queries
- Zero-runtime overhead
- Excellent TypeScript support
- Easy migrations

**Caching**: Redis
- In-memory data store
- Queue position caching
- Session management
- Rate limiting

**File Storage**: AWS S3
- Scalable file storage
- CDN integration
- Automatic backups
- Cost-effective

**Payment Processing**: Stripe
- Secure payment handling
- Multiple payment methods
- Payout management
- PCI compliance

**SMS & OTP**: Twilio
- SMS delivery
- OTP verification
- Reliable delivery
- Global coverage

**Email**: SendGrid
- Email delivery
- Template support
- Analytics
- Deliverability

**Real-time Communication**: Socket.io
- WebSocket server
- Room-based messaging
- Event broadcasting
- Scalable architecture

**Monitoring**: Sentry
- Error tracking
- Performance monitoring
- Release tracking
- User session replay

**Testing**: Vitest + Supertest
- Unit testing
- API endpoint testing
- Integration testing

### Deployment
**Mobile**: Expo Application Services (EAS)
- EAS Build: iOS/Android builds
- EAS Submit: App Store/Play Store submission
- EAS Updates: OTA updates

**Backend**: Vercel or Railway
- Auto-scaling
- Git integration
- PostgreSQL support
- Easy deployment

**Database**: Managed PostgreSQL
- Automatic backups
- High availability
- Monitoring
- No maintenance

**CI/CD**: GitHub Actions
- Automated testing
- Build pipeline
- EAS integration
- Deploy on merge

---

## PART 2: DESIGN SYSTEM

### Color Palette
| Color Name | Hex Code | RGB | Usage |
|-----------|----------|-----|-------|
| Primary Blue | #0052CC | 0, 82, 204 | Primary actions, buttons, links |
| Dark Blue | #001F5C | 0, 31, 92 | Backgrounds, headers |
| Light Blue | #E3F2FD | 227, 242, 253 | Light backgrounds |
| Sky Blue | #1E88E5 | 30, 136, 229 | Secondary actions |
| White | #FFFFFF | 255, 255, 255 | Cards, surfaces |
| Light Gray | #F5F5F5 | 245, 245, 245 | Secondary backgrounds |
| Medium Gray | #9E9E9E | 158, 158, 158 | Secondary text |
| Dark Gray | #424242 | 66, 66, 66 | Primary text |
| Success Green | #4CAF50 | 76, 175, 80 | Success states |
| Warning Orange | #FF9800 | 255, 152, 0 | Warnings |
| Error Red | #F44336 | 244, 67, 54 | Errors |
| Info Cyan | #00BCD4 | 0, 188, 212 | Information |

### Typography
**Font Family**: Poppins (Google Fonts)
- Modern, geometric sans-serif
- Excellent mobile readability
- Professional appearance
- All weights: 300, 400, 500, 600, 700, 800

**Font Sizes & Weights**:
- Display Large: 32px, 700 (Bold)
- Display Medium: 28px, 700 (Bold)
- Heading 1: 24px, 700 (Bold)
- Heading 2: 20px, 600 (SemiBold)
- Heading 3: 18px, 600 (SemiBold)
- Body Large: 16px, 500 (Medium)
- Body Medium: 14px, 400 (Regular)
- Body Small: 12px, 400 (Regular)
- Caption: 11px, 400 (Regular)
- Button: 16px, 600 (SemiBold)

### Spacing System
- XS: 4px
- SM: 8px
- MD: 12px
- LG: 16px
- XL: 20px
- 2XL: 24px
- 3XL: 32px
- 4XL: 40px

### Component Specifications
**Buttons**:
- Primary: #0052CC bg, white text, 48px height, 12px radius
- Secondary: #F5F5F5 bg, #0052CC text, 48px height, 12px radius
- Tertiary: transparent bg, #0052CC text, 48px height, 12px radius

**Cards**:
- Background: #FFFFFF
- Border Radius: 16px
- Padding: 16px
- Shadow: 0px 2px 8px rgba(0, 0, 0, 0.08)

**Input Fields**:
- Background: #FFFFFF
- Border: 1px solid #F0F0F0
- Border Radius: 12px
- Height: 48px
- Focus: Border #0052CC, shadow glow

**Badges**:
- Success: #4CAF50 bg, white text, 20px radius
- Pending: #FF9800 bg, white text
- Error: #F44336 bg, white text
- Active: #0052CC bg, white text

---

## PART 3: DATABASE SCHEMA

### Core Tables

#### Users Table
```sql
CREATE TABLE users (
  id UUID PRIMARY KEY,
  email VARCHAR(255) UNIQUE NOT NULL,
  phone VARCHAR(20) UNIQUE NOT NULL,
  password_hash VARCHAR(255) NOT NULL,
  role ENUM('customer', 'individual_provider', 'business_provider') NOT NULL,
  full_name VARCHAR(255) NOT NULL,
  profile_picture_url VARCHAR(255),
  bio TEXT,
  address VARCHAR(255),
  city VARCHAR(100),
  state VARCHAR(100),
  zip_code VARCHAR(20),
  kyc_status ENUM('pending', 'approved', 'rejected') DEFAULT 'pending',
  kyc_document_url VARCHAR(255),
  is_verified BOOLEAN DEFAULT FALSE,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);
```

#### Services Table
```sql
CREATE TABLE services (
  id UUID PRIMARY KEY,
  provider_id UUID NOT NULL REFERENCES users(id),
  name VARCHAR(255) NOT NULL,
  description TEXT,
  category VARCHAR(100) NOT NULL,
  price DECIMAL(10, 2) NOT NULL,
  duration_minutes INT NOT NULL,
  is_available BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

#### Bookings Table
```sql
CREATE TABLE bookings (
  id UUID PRIMARY KEY,
  customer_id UUID NOT NULL REFERENCES users(id),
  service_id UUID NOT NULL REFERENCES services(id),
  provider_id UUID NOT NULL REFERENCES users(id),
  booking_date DATE NOT NULL,
  booking_time TIME NOT NULL,
  status ENUM('pending', 'confirmed', 'in_progress', 'completed', 'cancelled') DEFAULT 'pending',
  token_number VARCHAR(50),
  queue_position INT,
  total_amount DECIMAL(10, 2) NOT NULL,
  payment_status ENUM('pending', 'completed', 'failed') DEFAULT 'pending',
  payment_method VARCHAR(50),
  notes TEXT,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

#### Queue Management Table
```sql
CREATE TABLE queue_management (
  id UUID PRIMARY KEY,
  booking_id UUID NOT NULL REFERENCES bookings(id),
  provider_id UUID NOT NULL REFERENCES users(id),
  current_position INT NOT NULL,
  total_in_queue INT NOT NULL,
  estimated_wait_minutes INT,
  status ENUM('waiting', 'in_service', 'completed', 'no_show') DEFAULT 'waiting',
  started_at TIMESTAMP,
  completed_at TIMESTAMP,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

#### Reviews & Ratings Table
```sql
CREATE TABLE reviews (
  id UUID PRIMARY KEY,
  booking_id UUID NOT NULL REFERENCES bookings(id),
  customer_id UUID NOT NULL REFERENCES users(id),
  provider_id UUID NOT NULL REFERENCES users(id),
  rating INT NOT NULL CHECK (rating >= 1 AND rating <= 5),
  review_text TEXT,
  images_url JSON,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

#### Business Employees Table
```sql
CREATE TABLE business_employees (
  id UUID PRIMARY KEY,
  business_id UUID NOT NULL REFERENCES users(id),
  employee_id UUID NOT NULL REFERENCES users(id),
  role VARCHAR(100) NOT NULL,
  is_active BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

#### Transactions Table
```sql
CREATE TABLE transactions (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES users(id),
  booking_id UUID REFERENCES bookings(id),
  amount DECIMAL(10, 2) NOT NULL,
  type ENUM('payment', 'refund', 'payout') NOT NULL,
  status ENUM('pending', 'completed', 'failed') DEFAULT 'pending',
  payment_gateway VARCHAR(50),
  gateway_transaction_id VARCHAR(255),
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

#### Notifications Table
```sql
CREATE TABLE notifications (
  id UUID PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES users(id),
  type VARCHAR(50) NOT NULL,
  title VARCHAR(255) NOT NULL,
  message TEXT NOT NULL,
  is_read BOOLEAN DEFAULT FALSE,
  data JSON,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);
```

---

## PART 4: API SPECIFICATIONS

### Authentication Endpoints

#### POST /auth/register
**Request**:
```json
{
  "email": "user@example.com",
  "phone": "+919876543210",
  "password": "SecurePass123!",
  "full_name": "John Doe",
  "role": "customer"
}
```
**Response**: { token, refreshToken, user }
**Status**: 201 Created

#### POST /auth/login
**Request**:
```json
{
  "email": "user@example.com",
  "password": "SecurePass123!"
}
```
**Response**: { token, refreshToken, user }
**Status**: 200 OK

#### POST /auth/send-otp
**Request**: { phone: "+919876543210" }
**Response**: { message: "OTP sent", expiresIn: 600 }
**Status**: 200 OK

#### POST /auth/verify-otp
**Request**: { phone: "+919876543210", otp: "123456" }
**Response**: { token, refreshToken, user }
**Status**: 200 OK

#### POST /auth/refresh-token
**Request**: { refreshToken: "token" }
**Response**: { token, refreshToken }
**Status**: 200 OK

### User Endpoints

#### GET /users/profile
**Response**: { user: User }
**Status**: 200 OK

#### PUT /users/profile
**Request**: { full_name, bio, address, city, state, zip_code }
**Response**: { user: User }
**Status**: 200 OK

#### POST /users/upload-kyc
**Request**: FormData with document file
**Response**: { kyc_document_url, status: "pending" }
**Status**: 201 Created

#### GET /users/kyc-status
**Response**: { status: "pending|approved|rejected", document_url }
**Status**: 200 OK

### Service Endpoints

#### GET /services
**Query**: { category?, rating?, location?, page, limit }
**Response**: { services: Service[], total, page, limit }
**Status**: 200 OK

#### GET /services/:id
**Response**: { service: Service, provider: User, reviews: Review[] }
**Status**: 200 OK

#### POST /services (Provider only)
**Request**: { name, description, category, price, duration_minutes }
**Response**: { service: Service }
**Status**: 201 Created

#### PUT /services/:id (Provider only)
**Request**: { name?, description?, price?, duration_minutes?, is_available? }
**Response**: { service: Service }
**Status**: 200 OK

#### DELETE /services/:id (Provider only)
**Response**: { message: "Service deleted" }
**Status**: 200 OK

### Booking Endpoints

#### POST /bookings
**Request**: { service_id, booking_date, booking_time, payment_method }
**Response**: { booking: Booking, token_number: "A-125" }
**Status**: 201 Created

#### GET /bookings
**Query**: { status?, page, limit }
**Response**: { bookings: Booking[], total, page, limit }
**Status**: 200 OK

#### GET /bookings/:id
**Response**: { booking: Booking, queue_status: QueueStatus }
**Status**: 200 OK

#### PUT /bookings/:id/status
**Request**: { status: "confirmed|in_progress|completed|cancelled" }
**Response**: { booking: Booking }
**Status**: 200 OK

#### POST /bookings/:id/cancel
**Request**: { reason?: string }
**Response**: { booking: Booking, refund_amount: number }
**Status**: 200 OK

#### POST /bookings/:id/reschedule
**Request**: { new_date, new_time }
**Response**: { booking: Booking, new_token_number }
**Status**: 200 OK

### Queue Management Endpoints

#### GET /queue/:provider_id
**Response**: { current_position, total_in_queue, estimated_wait_minutes, queue_list }
**Status**: 200 OK

#### PUT /queue/:booking_id/next
**Request**: {}
**Response**: { next_customer: Customer, message: "Customer called" }
**Status**: 200 OK

#### PUT /queue/:booking_id/skip
**Request**: {}
**Response**: { message: "Customer skipped" }
**Status**: 200 OK

#### PUT /queue/:booking_id/hold
**Request**: {}
**Response**: { message: "Token held" }
**Status**: 200 OK

#### POST /queue/:booking_id/emergency
**Request**: { priority: "high" }
**Response**: { message: "Emergency token created" }
**Status**: 201 Created

### Payment Endpoints

#### POST /payments/create-intent
**Request**: { booking_id, amount }
**Response**: { clientSecret, paymentIntentId }
**Status**: 201 Created

#### POST /payments/confirm
**Request**: { paymentIntentId, booking_id }
**Response**: { status: "succeeded|failed", transaction_id }
**Status**: 200 OK

#### GET /payments/history
**Query**: { page, limit }
**Response**: { transactions: Transaction[], total }
**Status**: 200 OK

### Reviews Endpoints

#### POST /reviews
**Request**: { booking_id, rating, review_text, images }
**Response**: { review: Review }
**Status**: 201 Created

#### GET /reviews/:provider_id
**Query**: { page, limit }
**Response**: { reviews: Review[], average_rating, total_reviews }
**Status**: 200 OK

### Notifications Endpoints

#### GET /notifications
**Query**: { page, limit }
**Response**: { notifications: Notification[], unread_count }
**Status**: 200 OK

#### PUT /notifications/:id/read
**Response**: { notification: Notification }
**Status**: 200 OK

#### DELETE /notifications/:id
**Response**: { message: "Notification deleted" }
**Status**: 200 OK

### WebSocket Events (Real-time)

#### Queue Updates
```
Event: "queue:update"
Data: { booking_id, position, total_in_queue, estimated_wait }
Frequency: Every 30 seconds or on change
```

#### Booking Status
```
Event: "booking:status-change"
Data: { booking_id, status, timestamp }
Frequency: On status change
```

#### Provider Location
```
Event: "provider:location-update"
Data: { provider_id, latitude, longitude, eta_minutes }
Frequency: Every 10 seconds
```

#### Notifications
```
Event: "notification:new"
Data: { notification_id, title, message, type }
Frequency: Real-time
```

---

## PART 5: COMPLETE USER FLOWS & FUNCTIONALITY

### CUSTOMER USER FLOW

#### Flow 1: App Launch & Onboarding
1. **Splash Screen 1**: Logo animation (2-3 seconds)
2. **Splash Screen 2**: Feature highlight - "Digital Token Booking" (3-4 seconds)
3. **Splash Screen 3**: Feature highlight - "Connect with Providers" (3-4 seconds)
4. **Role Selection**: User selects "Customer" role
5. **Login/Register**: 
   - If new: Register with email, phone, password
   - Send OTP to phone/email
   - Verify OTP
   - Set password
6. **Profile Setup**: 
   - Upload profile picture
   - Enter full name, address, city, state, zip
   - Save profile
7. **Dashboard**: Redirected to Customer Dashboard

#### Flow 2: Search & Book Service
1. **Customer Dashboard**: 
   - Greeting message
   - Search bar visible
   - Popular services displayed
   - Upcoming token shown (if any)
2. **Service Search**:
   - User taps search bar or "View All"
   - Browse services by category
   - Filter by location, rating, price
   - Scroll through results
3. **Provider Profile**:
   - Tap service card
   - View provider details (name, rating, reviews, bio)
   - See working hours
   - Read customer reviews
4. **Service Selection**:
   - Tap "Book Service"
   - View service details (price, duration)
   - Select available time slot
   - Tap "Select Time Slot"
5. **Booking Confirmation**:
   - Review provider, service, date/time
   - View total price
   - Select payment method (Card, UPI, Wallet, Cash)
   - Tap "Confirm Booking"
6. **Payment**:
   - If online payment: Process via Stripe
   - Show payment confirmation
   - Generate token number (e.g., "A-125")
7. **Booking Success**:
   - Display token number
   - Show booking details
   - Offer to view live queue

#### Flow 3: Live Queue Tracking
1. **Live Queue Screen**:
   - Display current token number
   - Show position in queue (e.g., "Position: 3 of 15")
   - Display estimated wait time (e.g., "~25 minutes")
   - Show provider details
   - Real-time updates every 30 seconds
2. **Queue Updates**:
   - Position decreases as customers ahead are served
   - Wait time updates
   - When position reaches 1: Notification "You're next"
   - When position reaches 0: Notification "Your turn"
3. **Cancel Booking**:
   - Option to cancel with reason
   - Refund processed
   - Booking marked as cancelled

#### Flow 4: Service Completion & Rating
1. **Service Completion**:
   - Provider marks service as complete
   - Notification sent to customer
   - Screen shows "Service Completed"
2. **Rating & Review**:
   - Prompt to rate service (1-5 stars)
   - Optional review text
   - Optional photo upload
   - Tap "Submit Review"
3. **Review Submitted**:
   - Confirmation message
   - Redirect to booking history

#### Flow 5: Booking History & Management
1. **Booking History Screen**:
   - Tabs: Upcoming, Completed, Cancelled
   - List of bookings with status
   - Quick action buttons (Reschedule, Cancel, Rate)
2. **Booking Details**:
   - Full booking information
   - Status timeline
   - Current queue position (if active)
   - Contact provider option
   - Reschedule/Cancel buttons
3. **Reschedule Booking**:
   - Select new date/time
   - Confirm new booking
   - New token generated
   - Old booking cancelled

#### Flow 6: Emergency Service Request
1. **Emergency Request**:
   - Tap emergency button
   - Select service type (Emergency)
   - Enter patient details
   - Current location auto-filled
   - Describe symptoms/issue
   - Optional: Upload image
   - Tap "Request Emergency Service"
2. **Emergency Confirmation**:
   - Request ID generated
   - Status: "Pending" → "Assigned" → "En Route" → "Arrived"
   - Provider details displayed
   - Live map tracking
   - ETA shown
   - Contact provider button
3. **Service Completion**:
   - Provider marks complete
   - Payment processed
   - Rating prompt

#### Flow 7: Notifications & Settings
1. **Notifications**:
   - View all notifications (booking, queue, payment, promotional)
   - Mark as read/unread
   - Delete notification
   - Tap to navigate to relevant screen
2. **Notification Settings**:
   - Toggle notification types (bookings, queue, payments, promotions)
   - Set quiet hours
   - Choose notification sound
3. **User Settings**:
   - View/edit profile
   - Change password
   - Privacy settings
   - Dark/Light mode
   - Logout
   - Delete account

---

### INDIVIDUAL SERVICE PROVIDER FLOW

#### Flow 1: Provider Onboarding
1. **Splash Screens**: Same as customer (3 screens)
2. **Role Selection**: Select "Individual Service Provider"
3. **Registration**: Email, phone, password
4. **OTP Verification**: Verify phone/email
5. **KYC Verification**:
   - Upload government ID
   - Enter ID number
   - Select date of birth
   - Verify address
   - Submit for verification
6. **Verification Pending**: 
   - Show verification status
   - Timeline of verification steps
7. **Profile Setup**:
   - Upload profile picture
   - Enter professional title (Doctor, Electrician, etc.)
   - Bio/description
   - Select services offered
   - Set working hours
   - Enter location
   - Set pricing for each service
8. **Provider Dashboard**: Redirected after approval

#### Flow 2: Manage Bookings & Queue
1. **Provider Dashboard**:
   - Welcome message
   - Key metrics (total bookings, earnings, rating)
   - Today's schedule
   - Pending requests
   - Recent reviews
2. **Bookings Screen**:
   - Tabs: Today, Upcoming, Past
   - List of bookings
   - Status badges
   - Action buttons (Accept, Reject, Complete, Reschedule)
3. **Accept Booking**:
   - Tap "Accept" button
   - Booking status changes to "Confirmed"
   - Customer notified
   - Booking added to today's schedule
4. **Reject Booking**:
   - Tap "Reject" button
   - Select rejection reason
   - Customer notified
   - Refund processed
5. **Queue Management Screen**:
   - Current customer details
   - Queue list (next in line)
   - Timer for current service
   - Actions: Next Patient, Skip, Hold, Emergency
6. **Serve Customer**:
   - Tap "Next Patient"
   - Current customer updated
   - Queue position decreases for waiting customers
   - Timer starts
7. **Complete Service**:
   - Tap "Complete" button
   - Service marked as complete
   - Customer notified
   - Next customer called
   - Payment processed
8. **Emergency Priority**:
   - Tap "Emergency" button
   - Add emergency patient
   - Move to top of queue
   - Serve immediately

#### Flow 3: Earnings & Payouts
1. **Earnings Screen**:
   - Total earnings (current period)
   - Earnings breakdown by service
   - Transaction history
   - Withdrawal options
2. **Request Payout**:
   - Tap "Request Payout"
   - Enter amount
   - Select bank account
   - Confirm payout
   - Status: Pending → Completed
3. **View Transactions**:
   - List of all transactions
   - Date, service, amount, status
   - Filter by date range

#### Flow 4: Profile & Settings
1. **Profile Management**:
   - Edit profile picture
   - Update bio
   - Modify services offered
   - Update pricing
   - Change working hours
2. **Availability**:
   - Toggle Online/Offline status
   - When offline: No new bookings accepted
   - When online: Receive new booking requests
3. **Notification Preferences**:
   - Toggle booking notifications
   - Toggle queue updates
   - Toggle payment alerts
4. **Account Settings**:
   - Change password
   - Privacy settings
   - Logout
   - Delete account

#### Flow 5: Reviews & Ratings
1. **View Reviews**:
   - Average rating displayed
   - Total reviews count
   - List of customer reviews
   - Each review shows: rating, text, date
2. **Respond to Reviews**:
   - Option to reply to reviews
   - Thank customers for feedback
   - Address concerns

---

### BUSINESS PROVIDER FLOW

#### Flow 1: Business Onboarding
1. **Splash Screens**: Same as others (3 screens)
2. **Role Selection**: Select "Business Provider"
3. **Registration**: Email, phone, password
4. **OTP Verification**: Verify phone/email
5. **KYC Verification**:
   - Upload company registration
   - Enter GST number
   - Verify company address
   - Upload company documents
6. **Business Profile Setup**:
   - Company name
   - Company logo
   - Company description
   - Number of employees
   - Services offered
   - Subscription plan selection
7. **Business Dashboard**: Redirected after approval

#### Flow 2: Employee Management
1. **Employee Management Screen**:
   - List of employees
   - Add employee button
   - Each employee shows: name, role, status
2. **Add Employee**:
   - Tap "Add Employee"
   - Enter employee details (name, email, phone, role)
   - Send invitation link
   - Employee registers and joins
3. **Edit Employee**:
   - Tap employee card
   - Update role, status
   - Modify permissions
4. **Remove Employee**:
   - Tap "Remove" button
   - Confirm removal
   - Employee access revoked
5. **View Employee Schedule**:
   - See employee's bookings
   - View working hours
   - Monitor performance

#### Flow 3: Manage Business Bookings
1. **Business Bookings Screen**:
   - Tabs: Today, Upcoming, Past
   - List of all bookings
   - Filter by employee
   - Bulk actions (optional)
2. **Assign Booking**:
   - Tap booking
   - Select employee to assign
   - Employee notified
   - Booking added to employee's schedule
3. **Monitor Bookings**:
   - Real-time status updates
   - Employee performance tracking
   - Customer satisfaction metrics

#### Flow 4: Business Reports & Analytics
1. **Reports Screen**:
   - Date range selector
   - Revenue summary
   - Booking statistics
   - Employee performance
   - Customer satisfaction metrics
2. **View Charts**:
   - Revenue over time (line chart)
   - Bookings by employee (bar chart)
   - Customer satisfaction (gauge)
3. **Export Reports**:
   - Download as PDF
   - Email report
   - Schedule recurring reports

#### Flow 5: Subscription & Billing
1. **Subscription Management**:
   - View current plan
   - Plan details (features, pricing)
   - Upgrade/downgrade option
2. **Billing History**:
   - List of invoices
   - Payment dates
   - Amount paid
   - Download invoice
3. **Payment Methods**:
   - Add/remove payment methods
   - Set default payment method

---

## PART 6: STEP-BY-STEP IMPLEMENTATION GUIDE

### Phase 1: Project Setup (Week 1)
1. Initialize React Native + Expo project
2. Configure NativeWind and Tailwind
3. Set up Expo Router navigation
4. Configure theme and design tokens
5. Set up TypeScript configuration
6. Initialize git repository
7. Set up CI/CD with GitHub Actions

### Phase 2: Backend Infrastructure (Week 2)
1. Set up Node.js + Express server
2. Configure PostgreSQL database
3. Set up Drizzle ORM and migrations
4. Configure Redis for caching
5. Set up tRPC server
6. Configure Socket.io for real-time
7. Set up environment variables

### Phase 3: Authentication (Week 3)
1. Implement user registration endpoint
2. Implement login endpoint
3. Implement OTP generation and verification
4. Implement JWT token management
5. Set up Expo SecureStore for token storage
6. Implement refresh token logic
7. Create authentication screens (Login, Register, OTP, Forgot Password)
8. Test authentication flows

### Phase 4: User Profiles & KYC (Week 4)
1. Create user profile endpoints
2. Implement profile picture upload to S3
3. Create KYC verification endpoints
4. Implement document upload
5. Create profile setup screens
6. Create KYC verification screens
7. Create verification status screen
8. Test profile and KYC flows

### Phase 5: Services Management (Week 5)
1. Create services database schema
2. Implement service CRUD endpoints
3. Implement service search with filters
4. Create service listing screens
5. Create provider profile screen
6. Create service selection screen
7. Implement service ratings and reviews
8. Test service flows

### Phase 6: Bookings & Queue System (Week 6)
1. Create bookings database schema
2. Implement booking creation endpoint
3. Implement queue management logic
4. Create token generation system
5. Implement real-time queue updates via Socket.io
6. Create booking confirmation screen
7. Create live queue tracking screen
8. Create booking history screen
9. Test booking and queue flows

### Phase 7: Payment Integration (Week 7)
1. Set up Stripe integration
2. Implement payment intent creation
3. Implement payment confirmation
4. Create payment screen
5. Implement payment success/failure handling
6. Set up refund logic
7. Create transaction history
8. Test payment flows

### Phase 8: Real-time Features (Week 8)
1. Set up Socket.io server
2. Implement queue update broadcasting
3. Implement booking status updates
4. Implement provider location tracking
5. Implement real-time notifications
6. Create WebSocket event handlers
7. Test real-time features

### Phase 9: Notifications (Week 9)
1. Set up Twilio for SMS/OTP
2. Set up SendGrid for email
3. Implement push notifications via Expo
4. Create notification database schema
5. Implement notification endpoints
6. Create notifications screen
7. Create notification settings screen
8. Test notification flows

### Phase 10: Customer Features (Week 10)
1. Create customer dashboard
2. Implement service search
3. Implement booking flow
4. Implement queue tracking
5. Implement rating and reviews
6. Create booking management screens
7. Test customer flows

### Phase 11: Provider Features (Week 11)
1. Create provider dashboard
2. Implement booking management
3. Implement queue management
4. Implement earnings tracking
5. Implement payout system
6. Create provider screens
7. Test provider flows

### Phase 12: Business Provider Features (Week 12)
1. Create business dashboard
2. Implement employee management
3. Implement business bookings
4. Implement reports and analytics
5. Create business screens
6. Test business flows

### Phase 13: Emergency Services (Week 13)
1. Implement emergency request creation
2. Implement emergency priority queue
3. Create emergency screens
4. Test emergency flows

### Phase 14: Home Services (Week 14)
1. Implement home service search
2. Implement provider location tracking
3. Create home service screens
4. Test home service flows

### Phase 15: Testing & QA (Week 15)
1. Unit testing (Vitest)
2. Component testing (React Native Testing Library)
3. API testing (Supertest)
4. Integration testing
5. End-to-end testing
6. Performance testing
7. Security testing
8. Bug fixes and optimization

### Phase 16: Deployment & Launch (Week 16)
1. Build iOS and Android apps via EAS
2. Submit to App Store and Play Store
3. Deploy backend to Vercel/Railway
4. Set up monitoring (Sentry)
5. Configure CI/CD pipeline
6. Launch app
7. Monitor and support

---

## PART 7: ALL 41 SCREENS DETAILED SPECIFICATIONS

### PHASE 1: SPLASH SCREENS (3 screens)

**Screen 1: Splash Screen 1 - Logo/Branding**
- Background: #001F5C
- Center: TokenX logo (animated)
- Below: "TokenX" text (28px, bold, white)
- Bottom: Loading indicator (3 dots, #0052CC)
- Duration: 2-3 seconds
- Next: Splash Screen 2
- Functionality: Auto-advance after duration

**Screen 2: Splash Screen 2 - Feature Highlight 1**
- Background: #001F5C
- Top: Illustration (digital tokens)
- Center: "Digital Token Booking" (28px, bold, white)
- Below: "No more physical waiting lines" (14px, regular, white)
- Bottom: Skip button + loading indicator
- Duration: 3-4 seconds
- Next: Splash Screen 3
- Functionality: Tap skip to advance, auto-advance after duration

**Screen 3: Splash Screen 3 - Feature Highlight 2**
- Background: #001F5C
- Top: Illustration (service providers)
- Center: "Connect with Service Providers" (28px, bold, white)
- Below: "Find and book services instantly" (14px, regular, white)
- Bottom: "Get Started" button (primary blue)
- Duration: 3-4 seconds
- Next: Role Selection Screen
- Functionality: Tap "Get Started" to proceed, auto-advance after duration

### PHASE 2: AUTHENTICATION (6 screens)

**Screen 4: Role Selection Screen**
- Header: "TokenX" (white on #001F5C)
- Title: "Choose Your Role" (24px, bold, #424242)
- Subtitle: "Select how you want to use TokenX" (14px, #9E9E9E)
- Three role cards (stacked):
  - Card 1: Icon + "Customer" + description
  - Card 2: Icon + "Individual Service Provider" + description
  - Card 3: Icon + "Business Provider" + description
- Each card: Tap to select, highlight on selection
- Continue button: Disabled until selection, enabled after
- Functionality: Select role, navigate to login/register

**Screen 5: Login Screen**
- Header: "TokenX" (white on #001F5C)
- Title: "Welcome Back" (24px, bold, #424242)
- Subtitle: "Sign in to your account" (14px, #9E9E9E)
- Email/Phone input: Placeholder, icon
- Password input: Placeholder, eye icon (show/hide)
- "Forgot Password?" link: Tap to navigate
- Login button: Primary blue, full width
- Divider: "OR"
- Social login: Google, Apple buttons
- Bottom: "Don't have an account? Register" link
- Functionality: Validate inputs, call login API, store token, navigate to dashboard

**Screen 6: Register Screen**
- Header: "TokenX" (white on #001F5C)
- Title: "Create Account" (24px, bold, #424242)
- Subtitle: "Join TokenX today" (14px, #9E9E9E)
- Full Name input
- Email input
- Phone input
- Password input: Strength indicator
- Confirm Password input
- Terms checkbox: "I agree to Terms & Conditions"
- Register button: Primary blue, full width
- Bottom: "Already have an account? Login" link
- Functionality: Validate inputs, call register API, navigate to OTP verification

**Screen 7: OTP Verification Screen**
- Header: "TokenX" (white on #001F5C)
- Title: "Verify Your Number" (24px, bold, #424242)
- Subtitle: "We've sent a code to +91 98765 43210" (14px, #9E9E9E)
- OTP input: 6 individual boxes
- Resend button: "Resend Code" with timer (00:30)
- Verify button: Primary blue, full width
- Edit link: "Edit phone number"
- Functionality: Input OTP, verify, navigate to profile setup or KYC

**Screen 8: Forgot Password Screen**
- Header: "TokenX" (white on #001F5C)
- Title: "Forgot Password?" (24px, bold, #424242)
- Subtitle: "Enter your email to reset your password" (14px, #9E9E9E)
- Email input: Placeholder
- Send Reset Link button: Primary blue, full width
- Back to Login link
- Functionality: Send reset email, navigate to password reset screen

**Screen 9: Password Reset Screen**
- Header: "TokenX" (white on #001F5C)
- Title: "Reset Password" (24px, bold, #424242)
- Subtitle: "Enter your new password" (14px, #9E9E9E)
- New Password input
- Confirm Password input
- Password Strength indicator: Visual bar
- Reset button: Primary blue, full width
- Bottom: "Back to Login" link
- Functionality: Validate passwords, call reset API, navigate to login

### PHASE 3: PROFILE & KYC (3 screens)

**Screen 10: Profile Setup Screen (Customer)**
- Header: "Complete Your Profile" (white on #001F5C)
- Profile Picture: Circular upload area (120px), camera icon
- Full Name input: Pre-filled
- Email input: Pre-filled
- Phone input: Pre-filled
- Address input
- City/State/Zip: Three inputs
- Save button: Primary blue, full width
- Skip button: Secondary, full width
- Functionality: Upload picture to S3, save profile, navigate to dashboard

**Screen 11: KYC Screen (Service Providers)**
- Header: "Complete Verification" (white on #001F5C)
- Title: "Know Your Customer (KYC)" (24px, bold, #424242)
- Government ID upload: Drag-drop area
- ID Number input
- Date of Birth: Date picker
- Address Verification: Address input
- Document Preview: Thumbnail
- Submit button: Primary blue, full width
- Progress indicator: 3 steps
- Functionality: Upload documents to S3, submit for verification, show pending status

**Screen 12: Verification Pending Screen**
- Header: "TokenX" (white on #001F5C)
- Status badge: "Pending Verification" (orange)
- Title: "Verification in Progress" (24px, bold, #424242)
- Timeline: 3 steps with status indicators
- Support info: Phone/email
- Back to Dashboard button: Primary blue, full width
- Functionality: Show verification status, poll for updates, navigate when approved

### PHASE 4: CUSTOMER DISCOVERY (5 screens)

**Screen 13: Customer Dashboard**
- Header: "TokenX" + bell icon (notifications)
- Greeting: "Hello, User 👋" (16px, medium)
- Title: "What service do you need?" (28px, bold, #424242)
- Search bar: Pill-shaped, magnifying glass icon
- Popular Services: 6 cards in 3x2 grid
- Upcoming Token: Card with gradient background
- Tab bar: 4 tabs (Home active, Search, Bookings, Profile)
- Functionality: Search, view popular services, view upcoming token, navigate tabs

**Screen 14: Service Search Screen**
- Header: "Search Services" (white on #001F5C)
- Search bar: Full width with filters icon
- Filter chips: Location, Rating, Price (horizontal scroll)
- Service provider cards: Vertical list
- Each card: Image, name, rating, reviews, distance
- Pagination: "Load More" button
- Empty state: Illustration if no results
- Functionality: Search, filter, load more, navigate to provider profile

**Screen 15: Provider Profile Screen**
- Header: Back button, share icon
- Provider banner: Large image (200px)
- Provider info: Name, rating, bio, location
- Services offered: Horizontal scrolling list
- Working hours: Text
- Book Service button: Primary blue, full width
- Reviews section: Scrollable list
- Functionality: View provider details, book service, view reviews

**Screen 16: Service Selection Screen**
- Header: "Select Service" (white on #001F5C)
- Service details: Name, description, price, duration
- Available time slots: Grid of time buttons
- Selected slot: #0052CC background, white text
- Select Time Slot button: Primary blue, full width
- Functionality: Select time slot, navigate to booking confirmation

**Screen 17: Booking Confirmation Screen**
- Header: "Confirm Booking" (white on #001F5C)
- Provider summary: Card with image, name, rating
- Service summary: Card with name, price, duration
- Selected date/time: "12 May 2024, 10:30 AM" (16px, bold)
- Total price: "₹500" (24px, bold, #0052CC)
- Payment method selector: Radio buttons (Card, UPI, Wallet, Cash)
- Confirm button: Primary blue, full width
- Cancel button: Secondary, full width
- Functionality: Review details, select payment method, confirm booking, navigate to payment

### PHASE 5: BOOKING & QUEUE (5 screens)

**Screen 18: Live Queue Tracking Screen**
- Header: "Queue Status" (white on #001F5C)
- Current token card: Gradient background (#0052CC to #003DA3)
  - Token number: "A-125" (32px, bold, white)
  - Position: "Position: 3 of 15" (16px, white)
  - Estimated wait: "~25 minutes" (14px, white)
- Queue visualization: Vertical timeline
- Provider details: Name, location, contact
- Cancel booking button: Secondary
- Notifications toggle: Switch
- Functionality: Real-time queue updates, cancel booking, enable/disable notifications

**Screen 19: Booking History Screen**
- Header: "Your Bookings" (white on #001F5C)
- Tabs: "Upcoming", "Completed", "Cancelled"
- Booking cards: Vertical list
- Each card: Provider name, service type, date/time, status badge, action buttons
- Empty state: Illustration if no bookings
- Functionality: View bookings by status, tap to view details, reschedule, cancel, rate

**Screen 20: Booking Detail Screen**
- Header: "Booking Details" (white on #001F5C)
- Booking ID: "BK-2024-12345" (12px, #9E9E9E)
- Provider card: Image, name, contact, location
- Service details: Name, price, duration
- Date/Time: "12 May 2024, 10:30 AM" (16px, bold)
- Status timeline: 4 steps
- Queue position: "Position: 3 of 15" (if active)
- Action buttons: Reschedule, Cancel, Rate Service, Contact Provider
- Functionality: View full booking details, perform actions

**Screen 21: Rating & Review Screen**
- Header: "Rate Service" (white on #001F5C)
- Service/Provider name: 20px, bold, #424242
- Star rating selector: 5 interactive stars
- Review text input: Placeholder "Share your experience"
- Photo upload: Optional
- Submit button: Primary blue, full width
- Skip button: Secondary, full width
- Functionality: Select rating, write review, upload photo, submit, navigate to booking history

**Screen 22: Payment Screen**
- Header: "Payment" (white on #001F5C)
- Order summary: Service name, price, taxes, total
- Total: "₹550" (24px, bold, #424242)
- Payment methods: Radio buttons (Card, UPI, Wallet, Cash)
- Selected method details: Input fields
- Security badge: "Secured by Stripe"
- Pay Now button: Primary blue, full width
- Cancel button: Secondary, full width
- Functionality: Select payment method, enter details, process payment via Stripe

### PHASE 6: PROVIDER DASHBOARD (6 screens)

**Screen 23: Provider Dashboard**
- Header: "TokenX" + settings icon
- Welcome: "Hello, Dr. Rajesh 👋" (16px, medium)
- Key metrics: 3 cards (Total Bookings, Earnings, Rating)
- Today's schedule: "3 appointments today"
- Pending requests: "2 new booking requests"
- Recent reviews: Latest review card
- Tab bar: 4 tabs (Home active, Bookings, Earnings, Profile)
- Functionality: View metrics, view pending requests, navigate tabs

**Screen 24: Provider Bookings Screen**
- Header: "Bookings" (white on #001F5C)
- Tabs: "Today", "Upcoming", "Past"
- Booking cards: Vertical list
- Each card: Customer name, service type, date/time, status badge, action buttons
- Action buttons: Accept, Reject, Complete, Reschedule
- Functionality: View bookings by status, accept/reject/complete bookings

**Screen 25: Patient/Customer Queue Screen**
- Header: "Queue Management" (white on #001F5C)
- Current patient card: Name, token number, time in queue
- Queue list: Vertical list of next patients
- Each item: Position, name, token number
- Current highlighted in #0052CC
- Action buttons: Next Patient, Skip, Hold, Emergency
- Current token time: Timer
- Functionality: View current patient, manage queue, call next patient, skip, hold, emergency

**Screen 26: Provider Profile Setup Screen**
- Header: "Complete Profile" (white on #001F5C)
- Profile picture: Circular upload area
- Full Name input
- Professional Title input
- Bio input: Multi-line
- Services offered: Multi-select checkboxes
- Working hours: Time pickers
- Location/Address input
- Pricing: Input for each service
- Save Profile button: Primary blue, full width
- Functionality: Upload picture, enter details, set services and pricing, save profile

**Screen 27: Earnings Screen**
- Header: "Earnings" (white on #001F5C)
- Total earnings: "₹45,000" (28px, bold, #0052CC)
- Period selector: "This Month" dropdown
- Earnings breakdown: Chart (pie or bar)
- Transaction history: Vertical list
- Each transaction: Date, service, amount, status
- Request Payout button: Primary blue, full width
- Payout history: List of past payouts
- Functionality: View earnings, request payout, view transaction history

**Screen 28: Provider Settings Screen**
- Header: "Settings" (white on #001F5C)
- Availability toggle: "Online/Offline" switch
- Service management: "Add/Edit/Remove Services" section
- Pricing management: List of services with prices
- Working hours: Time pickers
- Notification preferences: Toggles
- Account settings: Edit profile, change password
- Save Changes button: Primary blue, full width
- Functionality: Toggle availability, manage services, update settings

### PHASE 7: BUSINESS PROVIDER (4 screens)

**Screen 29: Business Dashboard**
- Header: "TokenX Business" (white on #001F5C)
- Company info: Logo, name, subscription status
- Key metrics: 3 cards (Total Bookings, Active Employees, Revenue)
- Employee list overview: 5 employees
- Recent bookings: Latest 3 bookings
- Tab bar: 5 tabs (Home active, Employees, Bookings, Reports, Settings)
- Functionality: View metrics, view employees, view bookings, navigate tabs

**Screen 30: Employee Management Screen**
- Header: "Employees" (white on #001F5C)
- Add Employee button: Primary blue, full width
- Employee list: Vertical list
- Each employee: Photo, name, role, status, action buttons
- Action buttons: Edit, Remove, View Schedule
- Search/filter: Search by name, filter by role
- Functionality: Add employee, edit, remove, view schedule

**Screen 31: Business Bookings Screen**
- Header: "Bookings" (white on #001F5C)
- Tabs: "Today", "Upcoming", "Past"
- Filter: Filter by employee
- Booking cards: Vertical list
- Each card: Customer name, service type, assigned employee, date/time, status
- Functionality: View bookings, filter by employee, assign employee

**Screen 32: Business Reports Screen**
- Header: "Reports" (white on #001F5C)
- Date range selector: "This Month" dropdown
- Revenue summary: "₹2,50,000" (28px, bold)
- Charts: Revenue over time, Bookings by employee, Customer satisfaction
- Export button: "Download Report" (secondary)
- Functionality: View reports, change date range, export report

### PHASE 8: EMERGENCY SERVICES (2 screens)

**Screen 33: Emergency Request Screen**
- Header: "Emergency Service" (white on #001F5C)
- Service type: "Emergency" badge (red)
- Patient/Customer details: Name, age, phone inputs
- Current location: Auto-filled with map preview
- Symptoms/Issue: Multi-line text input
- Image upload: Optional
- Request button: Primary red button, full width
- Functionality: Enter details, upload image, request emergency service

**Screen 34: Emergency Confirmation Screen**
- Header: "Emergency Status" (white on #001F5C)
- Request ID: "EM-2024-12345" (12px)
- Status badge: "Pending" → "Assigned" → "En Route" → "Arrived"
- Provider card: Name, photo, vehicle info
- Map view: Provider location and ETA
- ETA: "Arriving in 8 minutes" (16px, bold)
- Contact Provider button: Primary blue
- Cancel Request button: Secondary
- Functionality: View emergency status, real-time provider location, contact provider

### PHASE 9: HOME SERVICES (3 screens)

**Screen 35: Home Service Search Screen**
- Header: "Home Services" (white on #001F5C)
- Service type selector: Dropdown (Plumbing, Electrical, etc.)
- Location input: Auto-filled
- Date/Time selector: Date picker + time picker
- Filter options: Rating, price range
- Provider results: Vertical list
- Each provider: Card with image, name, rating, price, distance
- Book Service button: Per provider
- Functionality: Select service, location, date/time, filter, book service

**Screen 36: Service Provider Location Tracking Screen**
- Header: "Provider En Route" (white on #001F5C)
- Map view: Large map showing provider and customer locations
- Provider card: Name, photo, vehicle info, phone
- ETA: "Arriving in 12 minutes" (16px, bold, #0052CC)
- Live tracking: Provider position updates
- Contact Provider button: Primary blue
- Functionality: View map, see provider location, contact provider, real-time tracking

**Screen 37: Service Completion Screen**
- Header: "Service Complete" (white on #001F5C)
- Service summary: Service name, date, time, provider name
- Final amount: "₹500" (24px, bold, #0052CC)
- Payment method: "Cash" or "Card"
- Complete Service button: Primary blue
- Request Invoice button: Secondary
- Rating prompt: "Rate this service" with stars
- Functionality: Complete service, request invoice, rate service

### PHASE 10: NOTIFICATIONS & SETTINGS (4 screens)

**Screen 38: Notifications Screen**
- Header: "Notifications" (white on #001F5C)
- Notification list: Vertical list, sorted by date
- Each notification: Icon, title, message, time
- Mark as read/unread: Swipe or button
- Delete: Swipe or button
- Empty state: Illustration if no notifications
- Notification types: Booking, Queue, Payment, Promotional
- Functionality: View notifications, mark as read, delete, navigate to relevant screen

**Screen 39: Notification Settings Screen**
- Header: "Notification Settings" (white on #001F5C)
- Notification toggles: Booking confirmations, Queue updates, Payment alerts, Promotions, Reminders
- Sound preferences: Dropdown
- Quiet hours: Time pickers
- Save Preferences button: Primary blue, full width
- Functionality: Toggle notification types, set sound, set quiet hours, save

**Screen 40: User Settings Screen**
- Header: "Settings" (white on #001F5C)
- Account section: Account info, Change password
- Privacy section: Privacy settings, Data & privacy
- Preferences section: Language selector, Dark/Light mode toggle
- Danger zone: Logout button, Delete account button
- Functionality: Edit account, change password, privacy settings, logout, delete account

**Screen 41: Help & Support Screen**
- Header: "Help & Support" (white on #001F5C)
- FAQ section: Expandable FAQ items
- Contact Support button: Primary blue
- Report Issue form: Text input
- Links: Terms & Conditions, Privacy Policy
- App version: "Version 1.0.0" (12px, #9E9E9E)
- Functionality: View FAQs, contact support, report issue, view policies

---

## PART 8: CRITICAL IMPLEMENTATION NOTES

### Security Considerations
1. **JWT Tokens**: Short-lived (15 minutes), refresh tokens stored securely
2. **Password Hashing**: Use bcrypt with salt rounds ≥ 12
3. **HTTPS Only**: All API communications encrypted
4. **Rate Limiting**: Implement rate limiting on all endpoints
5. **Input Validation**: Validate and sanitize all user inputs
6. **SQL Injection Prevention**: Use parameterized queries (Drizzle handles this)
7. **CORS**: Restrict to known origins only
8. **Sensitive Data**: Never log passwords, tokens, or PII
9. **Biometric Auth**: Support Face ID/Fingerprint for sensitive operations
10. **Certificate Pinning**: Implement on mobile to prevent MITM attacks

### Performance Optimization
1. **Code Splitting**: Lazy load screens with Expo Router
2. **Image Optimization**: Use Expo Image with caching
3. **List Virtualization**: FlatList for large lists
4. **Memoization**: React.memo for expensive components
5. **Database Indexing**: Index frequently queried fields
6. **Query Optimization**: Avoid N+1 queries
7. **Caching**: Redis for frequently accessed data
8. **CDN**: CloudFront for static assets
9. **Bundle Size**: Monitor with expo-bundle-analyzer
10. **Lazy Loading**: Load data on demand, not all at once

### Scalability Considerations
1. **Microservices**: Consider splitting into services as app grows
2. **Load Balancing**: Use load balancer for backend
3. **Database Replication**: Master-slave setup for high availability
4. **Message Queue**: Consider RabbitMQ for async tasks
5. **Caching Layer**: Redis for frequently accessed data
6. **CDN**: CloudFront for media distribution
7. **Horizontal Scaling**: Design for stateless servers
8. **Monitoring**: Sentry for error tracking, DataDog for performance

### Testing Strategy
1. **Unit Tests**: Test individual functions and components
2. **Component Tests**: Test React components with user interactions
3. **API Tests**: Test endpoints with various inputs
4. **Integration Tests**: Test flows across multiple components
5. **E2E Tests**: Test complete user journeys
6. **Performance Tests**: Load testing, stress testing
7. **Security Tests**: Penetration testing, vulnerability scanning
8. **Accessibility Tests**: WCAG compliance testing

### Deployment Strategy
1. **Staging Environment**: Test all changes before production
2. **Blue-Green Deployment**: Zero-downtime deployments
3. **Canary Releases**: Gradual rollout to users
4. **Rollback Plan**: Quick rollback if issues occur
5. **Database Migrations**: Plan migrations carefully
6. **Monitoring**: Real-time monitoring of production
7. **Alerting**: Alert on errors, performance issues
8. **Documentation**: Document deployment process

---

## PART 9: ESTIMATED PROJECT TIMELINE

| Phase | Duration | Tasks |
|-------|----------|-------|
| Setup & Infrastructure | 1 week | Project setup, backend infrastructure, database |
| Authentication | 1 week | Login, register, OTP, password reset |
| Profiles & KYC | 1 week | User profiles, KYC verification |
| Services | 1 week | Service management, search, filtering |
| Bookings & Queue | 1 week | Booking system, queue management, real-time updates |
| Payments | 1 week | Stripe integration, payment processing |
| Real-time Features | 1 week | Socket.io, WebSocket events, live updates |
| Notifications | 1 week | SMS, email, push notifications |
| Customer Features | 1 week | Dashboard, search, booking, tracking |
| Provider Features | 1 week | Dashboard, booking management, earnings |
| Business Features | 1 week | Employee management, reports, analytics |
| Additional Features | 1 week | Emergency services, home services |
| Testing & QA | 1 week | Unit, integration, E2E testing |
| Deployment & Launch | 1 week | Build, submit, deploy, launch |
| **Total** | **16 weeks** | **Complete app ready for production** |

---

## PART 10: SUCCESS METRICS & KPIs

### User Metrics
- Monthly Active Users (MAU)
- Daily Active Users (DAU)
- User retention rate
- User acquisition cost (UAC)
- Lifetime value (LTV)

### Business Metrics
- Total bookings per month
- Revenue per month
- Average transaction value
- Customer satisfaction score (CSAT)
- Net Promoter Score (NPS)

### Technical Metrics
- App performance (load time < 3 seconds)
- API response time (< 200ms)
- Error rate (< 0.1%)
- Uptime (> 99.9%)
- Crash rate (< 0.01%)

### Provider Metrics
- Provider satisfaction score
- Average earnings per provider
- Provider retention rate
- Service completion rate

---

## CONCLUSION

This comprehensive specification provides everything needed to build TokenX - a production-ready, 
scalable digital service booking platform. The tech stack is modern and battle-tested, the design 
system ensures consistency, and the implementation guide provides clear direction for development.

Follow this specification closely, and you'll have a professional, feature-rich mobile app ready 
for market launch within 16 weeks.

**Next Steps**:
1. Review this specification with your team
2. Set up development environment
3. Begin Phase 1 (Project Setup)
4. Follow the implementation guide week by week
5. Test thoroughly before launch
6. Monitor and iterate based on user feedback

Good luck with your TokenX app development!
```

---

## HOW TO USE THIS PROMPT

### Step 1: Copy the Entire Prompt
- Select all text from the "MAIN PROMPT" section above
- Copy to clipboard (Ctrl+C or Cmd+C)

### Step 2: Go to Google AI Studio
- Visit [https://aistudio.google.com](https://aistudio.google.com)
- Create a new conversation
- Paste the prompt into the chat

### Step 3: Request Generation
- Add: "Please generate a comprehensive implementation guide based on this specification"
- Or: "Create a detailed development roadmap for this app"
- Or: "Generate database schema SQL based on this specification"

### Step 4: Get Results
- Google AI will generate detailed specifications
- You can ask follow-up questions
- Request specific implementations (e.g., "Generate the authentication API endpoints")

---

## ALTERNATIVE: REQUEST SPECIFIC OUTPUTS

You can also use follow-up prompts to get specific deliverables:

### For Database Schema
```
Based on the TokenX specification above, generate complete PostgreSQL schema 
with all tables, relationships, indexes, and constraints. Include migration 
scripts using Drizzle ORM syntax.
```

### For API Documentation
```
Generate complete OpenAPI/Swagger documentation for all TokenX API endpoints 
including request/response examples, error codes, and authentication requirements.
```

### For Component Architecture
```
Design the React Native component hierarchy for TokenX including folder structure, 
component composition, and data flow patterns.
```

### For Testing Strategy
```
Create a comprehensive testing strategy for TokenX including unit tests, 
integration tests, E2E tests, and test coverage targets.
```

### For Deployment Guide
```
Generate step-by-step deployment guide for TokenX including EAS build process, 
backend deployment to Vercel/Railway, database setup, and monitoring configuration.
```

---

## TIPS FOR BEST RESULTS

1. **Be Specific**: Ask for specific outputs (database schema, API docs, etc.)
2. **Iterate**: Ask follow-up questions to refine the output
3. **Request Examples**: Ask for code examples and implementation details
4. **Ask for Diagrams**: Request architecture diagrams, data flow diagrams
5. **Request Checklists**: Ask for implementation checklists and timelines
6. **Ask for Best Practices**: Request security best practices, performance tips
7. **Request Templates**: Ask for code templates and boilerplate
8. **Ask for Troubleshooting**: Request common issues and solutions

