# CraveLab — Web-Based Ordering & Campus Cafe Platform

![Course](https://img.shields.io/badge/Course-TMF3973%20Web%20Application%20Development-blue)
![Group](https://img.shields.io/badge/Group-LG01__G03-green)
![Frontend](https://img.shields.io/badge/Frontend-Flutter%20Web-02569B?logo=flutter)
![Backend](https://img.shields.io/badge/Backend-PHP%20REST%20API-777BB4?logo=php)
![Database](https://img.shields.io/badge/Database-MySQL-4479A1?logo=mysql)

**CraveLab** is a responsive, zero-install web application built for an affordable campus beverage and dessert cafe. Designed around a Business-to-Consumer (B2C) model, the platform bridges physical cafe operations with digital convenience—allowing university students, academic staff, and local working youths to browse menus, customise drinks and desserts, redeem loyalty rewards, and skip queues via scheduled store pickup or RM2.00 campus runner delivery.

---

## Table of Contents
1. [System Interfaces & Key Features](#system-interfaces--key-features)
2. [Menu & Pricing Overview](#menu--pricing-overview)
3. [Technology Stack & Architecture](#technology-stack--architecture)
4. [Project Structure](#project-structure)
5. [Local Installation & Setup](#local-installation--setup)
6. [Team Members & Roles](#team-members--roles)
7. [Git Workflow & Branching Strategy](#git-workflow--branching-strategy)
8. [Design & Documentation](#design--documentation)

---

## System Interfaces & Key Features

CraveLab connects four distinct role-based operational interfaces to a single centralised MySQL database:

### 1. Customer Web Portal (Guest & Registered Customer)
* **Interactive Menu & Customisation:** Categorised catalog (Coffee, Matcha, Milk Tea, Cakes, Brownies, Waffles, and Combo Packs) with real-time `In Stock` / `Sold-Out` badges, sweetness selectors (`0%`, `30%`, `50%`, `100%`), ice levels (iced drinks only), and paid add-ons with live MYR price calculation.
* **Persistent Cart & Fulfilment:** Server-side cart persistence across sessions/devices with support for **Scheduled Store Pickup** or **Campus Delivery (RM2.00 flat fee)**.
* **Online Checkout & 4-Digit Ticket:** Integration with Malaysian payment gateways (**Touch 'n Go eWallet, GrabPay, ShopeePay, DuitNow QR, FPX**), generating a unique **4-digit handover verification code** and live 10-second order status tracking.
* **Loyalty & Referral Engine:**
  * **Welcome Offer:** Automatic `20% OFF` voucher issued upon new account registration (with PDPA 2010 consent).
  * **Digital Stamp Card:** Earn `1 stamp` per full `RM10.00` spent (`5 stamps` = free topping up to RM2.00, `10 stamps` = free drink up to RM11.00, `15 stamps` = free dessert up to RM12.00).
  * **Peer Referrals:** Earn `RM3.00` web credit when a referred friend completes their first order.

### 2. Staff Web-POS & Live Kitchen Queue (Outlet Crew)
* Unified preparation queue synchronising incoming online orders and walk-in counter POS entries.
* Real-time status management (`Preparing` $\rightarrow$ `Ready for Pickup` / `Out for Delivery`).
* 4-digit customer code validation (locked after 5 failed attempts pending Admin override).

### 3. Campus Student Runner Portal (Delivery Personnel)
* Lightweight mobile browser view displaying paid campus delivery orders, drop-off locations, and customer contact details.
* Order claiming workflow (`Out for Delivery`) and 4-digit code verification upon handoff (`Delivered`).

### 4. Store Manager Dashboard (System Admin)
* Role-Based Access Control (RBAC) for managing staff and runner accounts.
* Menu item CRUD, dynamic combo bundle management, low-stock alerts, and instant `In Stock` / `Sold-Out` toggles.
* Promotional Web Push notification broadcaster, audit logs, and **Daily/Monthly Sales & Payment Reconciliation Reports** with CSV export.

---

## Menu & Pricing Overview

| Category | Items | Price Range (MYR) |
| :--- | :--- | :--- |
| **Coffee (Hot & Iced)** | Americano, Café Latte, Caramel Macchiato | RM 7.00 – RM 12.00 |
| **Matcha (Hot & Iced)** | Matcha Latte, Strawberry Matcha, Brown Sugar Matcha | RM 10.00 – RM 13.00 |
| **Milk Tea (Hot & Iced)** | Classic Milk Tea, Brown Sugar Milk Tea, Taro Milk Tea | RM 8.00 – RM 11.00 |
| **Cakes & Brownies** | Chocolate, Red Velvet, Burnt Cheesecake, Strawberry Shortcake, Classic/Walnut/Double Choc Brownies | RM 7.00 – RM 12.00 |
| **Waffles** | Original Butter, Chocolate, Strawberry, Matcha, Chocolate Banana | RM 8.00 – RM 12.00 |
| **Combo Bundles** | *Study Break Pack* (RM13.50), *Matcha Lover Pack* (RM19.50), *Deluxe Combo* (RM21.00) | RM 13.50 – RM 21.00 |
| **Optional Add-ons** | Boba/Pearl, Whipped Cream, Extra Choc Sauce (RM1.50), Extra Espresso Shot / Waffle Topping (RM2.00), Ice Cream Scoop (RM3.00) | RM 1.50 – RM 3.00 |

---

## Technology Stack & Architecture

* **Frontend:** Flutter SDK (compiled for Responsive Web across mobile, tablet, and desktop browsers)
* **Backend:** PHP 8.x RESTful API with native session/token authentication, salted password hashing, and server-side RBAC enforcement
* **Database:** MySQL (transactional order processing, ledger-based stamp/credit tracking, `UTC+8` Malaysia Time)
* **External Services:**
  * **Payments:** Touch 'n Go eWallet, GrabPay, ShopeePay, DuitNow QR, FPX
  * **Notifications & Auth:** Gmail SMTP (account verification & password resets), Web Push API (promotional alerts)

---

## Project Structure

```text
cravelab-web-app/
├── .github/                  # Issue templates, PR templates, and GitHub workflows
├── docs/                     # Business Plan, SRS Report, DFD, ERD, and Use Case diagrams
├── database/                 # MySQL schema (schema.sql) and initial menu data (seed.sql)
├── backend/                  # PHP RESTful API
│   ├── config/               # Database connection & environment configuration
│   ├── middleware/           # Session timeout & Role-Based Access Control (RBAC)
│   └── api/                  # Modular endpoints (auth, catalog, cart, orders, payments, loyalty, pos, runner, admin)
├── frontend/                 # Flutter Web application
│   ├── lib/
│   │   ├── core/             # API client, routes, themes, constants
│   │   ├── models/           # Data models (User, Item, Combo, Cart, Order)
│   │   ├── providers/        # Application state management
│   │   ├── screens/          # Customer, Staff Web-POS, Campus Runner, and Admin views
│   │   └── widgets/          # Reusable UI components
│   └── pubspec.yaml
├── .gitignore
└── README.md
```

---

## Local Installation & Setup

### Prerequisites
* **PHP 8.1+** & **MySQL 8.0+** (via XAMPP, Laragon, or Docker)
* **Flutter SDK 3.x+** (with Web support enabled: `flutter config --enable-web`)
* **Google Chrome** or **Microsoft Edge** for local web testing

### Step 1: Clone the Repository
```bash
git clone https://github.com/<your-username-or-org>/cravelab-web-app.git
cd cravelab-web-app
```

### Step 2: Database Configuration
1. Start your local MySQL server and open **phpMyAdmin** (or MySQL CLI).
2. Create a new database named `cravelab_db` with `utf8mb4_unicode_ci` collation.
3. Import `database/schema.sql` to create all tables defined in the ERD.
4. Import `database/seed.sql` to populate the initial beverages, desserts, add-ons, and combo bundles.

### Step 3: Backend Setup (PHP API)
1. Navigate to `backend/config/` and duplicate `config.example.php` as `config.php`:
   ```bash
   cp backend/config/config.example.php backend/config/config.php
   ```
2. Update `config.php` with your local MySQL host, database name (`cravelab_db`), username, password, and SMTP/payment sandbox keys.
3. Start the PHP development server (or point your Apache/Nginx virtual host to `backend/`):
   ```bash
   cd backend
   php -S localhost:8000
   ```

### Step 4: Frontend Setup (Flutter Web)
1. Open a new terminal, navigate to `frontend/`, and install Dart/Flutter packages:
   ```bash
   cd frontend
   flutter pub get
   ```
2. Ensure the API base URL in `frontend/lib/core/constants.dart` points to `http://localhost:8000`.
3. Launch the web application in Chrome:
   ```bash
   flutter run -d chrome
   ```

---

## Team Members & Roles

**Course:** TMF3973 Web Application Development — Universiti Malaysia Sarawak (UNIMAS)  
**Lecturer:** Nur Azima Alya Binti Narawi  
**Group:** LG01_G03

| Student Name | Student ID | Primary Module / SRS Contribution |
| :--- | :---: | :--- |
| **Victoria Natasha Willie** | 106646 | Non-Functional Requirements, Security & Compliance (PDPA 2010) |
| **Bruce Anak Ini** | 97306 | Project Scope, Objectives, Dependency & Version Management |
| **Wong Weng Mun** | 106728 | Authentication, RBAC, Product Catalog, Customisation & Loyalty Engine |
| **Corina Rosel Anak John Francis** | 103739 | UI/UX Wireframes, Screen Flows, Responsive Design & Accessibility |
| **Myra Anak Goldy** | 105312 | Requirements Traceability Matrix (RTM) & Quality Assurance |
| **Isabella Roselinni Anak Luis** | 104426 | System Architecture, User Classes, Operating Environment & Master SRS |
| **Bricolen Benjamin** | 98371 | DFD, ERD Database Schema, Cart/Checkout, POS, Runner & Admin Reports |

---

## Git Workflow & Branching Strategy

We follow a protected feature-branch workflow:
* `main` — Stable, demo-ready production branch (protected via GitHub Rulesets; requires 1 PR approval).
* `develop` — Active integration branch where completed features are merged and tested.
* `feat/<module-name>` — Individual feature branches created from `develop` (e.g., `feat/auth-rbac`, `feat/menu-catalog`, `feat/cart-checkout`, `feat/pos-queue`, `feat/runner-delivery`, `feat/admin-dashboard`).

**Commit Message Convention:**
* `feat:` New feature implementation (e.g., `feat: implement 4-digit pickup code generator`)
* `fix:` Bug fix (e.g., `fix: prevent sold-out combo items from being added to cart`)
* `docs:` Documentation updates (`README.md`, SQL schema comments)
* `style:` Flutter UI layout and responsive adjustments

---

## Design & Documentation

* **UI/UX Wireframes (Figma):** [CraveLab Wireframes](https://www.figma.com/design/GgFTxWA1ZTgFHvs3cO6ny7/CraveLab-Wireframes?node-id=0-1&t=AEyFizvuZ0aRaPlm-1)
* **Business Plan:** Located in `docs/business-plan/`
* **Software Requirements Specification (SRS):** Located in `docs/srs/`
