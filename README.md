# RouteMeAI

## Project Name
RouteMeAI

## General Project Summary
RouteMeAI is a mobile application that generates the most optimal travel routes based on users' current locations and preferences. The routes are calculated not through traditional permutation methods, but by an artificial intelligence (AI). This ensures that the routes are efficient and do not lead to performance loss. Especially in cities like Istanbul, filled with historical and touristic sites, the AI helps users discover structures they may have missed.

The app shapes the routes based on the types of locations users want to visit and the neighborhoods they wish to explore. Users have the right to modify the routes and can either use the suggested routes or those created by other users. The app provides step-by-step directions from the user's current location to the destination, and these directions are supported by user reviews, images, and information on location pins.

### Questions the App Will Ask in the First Stage:
1. **How many kilometers should the route be?**
   - Toggle button with two options: "X km" or "How many locations would you like to see?"

2. **How would you like to travel?**
   - The route will be created using available travel options: car, walking, or bicycle paths.

3. **Include visited locations in the route?**
   - Toggle button to choose either option.

4. **Starting Location:**
   - The app fetches the current location through a query, or the user can manually select a starting point.

5. **Ending Location:** (Optional)

6. **Categories:** The user selects their favorite location categories.

---

## Technical Project Summary
RouteMeAI is developed using **Flutter** and uses a **Flask** backend to perform route calculations. **Google Maps API** is used to retrieve location data, and the AI on the Flask side computes the route and presents it to the user. The user has the ability to customize the route.

Location data is stored on the **Supabase** cloud server, with **`coord_id`** and **`coord_order`** information stored in the **`user_routes`** table for each route. These routes are viewable in the user profile. The Flutter app, which communicates with Flask, retrieves and presents the route information based on the user's preferences.

### How the App Works:
1. **Login/Signup:** The user is authenticated using a **JWT token** after logging in.
2. **Token Management:** If the "Keep me logged in" box is checked, the **access token** remains valid indefinitely, and the **refresh token** is renewed every 2 hours.
3. **Pages:**
   - **Home:** Users view content from accounts they follow.
   - **Explore:** Users discover routes created by editors and other users.
   - **Map:** Users can view and filter pins on the map.
   - **Create Route:** Users specify the route features they want the AI to create.
   - **Profile:** Users view the routes they’ve created.
4. **Bottom Navigation Bar:** Provides navigation between pages.

---

## Social Media Component Project Summary
RouteMeAI is not only a route app but also a social platform. Users can share their visited places and display their experiences by sharing photos with other users. The app offers more than just showing that users have been to a location: photo sharing, real-time location tagging, and encouraging people to share their experiences within the community.

Particularly, **photo sharing** at visited places becomes an advantage. Users can share photos only when they are near the location (within about 100 meters). This creates a sense of an unmissable opportunity. Additionally, the visited places are marked on the map and appear in each user’s profile.

With its **social media** features, bike routes, walking paths, and public events are shared by users and editors and are displayed on the **Explore** page. This project aims to be an actively used platform worldwide.

---

**Written by:** Onur Ergençiçeği
