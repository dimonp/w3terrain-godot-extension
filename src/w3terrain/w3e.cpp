#include "w3e.h"

#include <cstddef>
#include <cmath>
#include <gsl/gsl>

namespace w3terr {

bool
W3e::initialize()
{
    Expects(map_cells_.empty());
    if (map_size_x_ > 0 && map_size_y_ > 0) {
        size_t array_size = calc_map_array_size(map_size_x_, map_size_y_);
        map_cells_.assign(array_size, {});

        for(int32_t i = 0; i < map_size_y_; ++i) {
            for(int32_t j = 0; j < map_size_x_; ++j) {
                W3eCell &cell_point = get_cellpoint(j,i);
                cell_point.ground_tileset = 0;
                cell_point.height_layer = kW3MapMapBaseHeightLayer;
                cell_point.ground_height = kW3MapMapBaseHeight;
            }
        }
        return true;
    }
    w3_log_error("nTileMap::CreateEmpty: Failed to create empty tilemap.");
    return false;
}

bool
W3e::check_dimension_2d(int32_t dim_2d_x, int32_t dim_2d_y)
{
    return dim_2d_x > 4 && dim_2d_y > 4 &&
        (dim_2d_x - 1) % 4 == 0 && (dim_2d_y - 1) % 4 == 0;
}

bool
W3e::set_dimension_2d(int32_t dim_2d_x, int32_t dim_2d_y)
{
    if (check_dimension_2d(dim_2d_x, dim_2d_y)) {
        map_size_x_ = dim_2d_x;
        map_size_y_ = dim_2d_y;
        return true;
    }
    return false;
}

bool
W3e::create_empty(
    int32_t dim_2d_x, int32_t dim_2d_y,
    uint32_t ground_tilesets, uint32_t geo_tilesets,
    float map_3d_offset_x, float map_3d_offset_z
) {
    map_3d_offset_x_ = map_3d_offset_x;
    map_3d_offset_z_ = map_3d_offset_z;
    number_of_ground_tilesets_ = ground_tilesets;
    number_of_geo_tilesets_ = geo_tilesets;
    map_cells_.clear();
    return set_dimension_2d(dim_2d_x, dim_2d_y) && initialize();
}

math::vector3
W3e::get_cellpoint_position(int32_t coord_2d_x, int32_t coord_2d_y) const noexcept
{
    math::vector3 pos = map_cellpoint_position_2d_to_3d(coord_2d_x, coord_2d_y);
    pos.y = get_cellpoint_total_height(coord_2d_x, coord_2d_y);
    return pos;
}

math::vector3
W3e::get_cellpoint_water_position(int32_t coord_2d_x, int32_t coord_2d_y) const noexcept
{
    math::vector3 pos = map_cellpoint_position_2d_to_3d(coord_2d_x, coord_2d_y);
    pos.y = get_cellpoint_water_height(coord_2d_x, coord_2d_y);
    return pos;
}

math::bbox3
W3e::calc_cell_bbox(int32_t coord_2d_x, int32_t coord_2d_y) const noexcept
{
    math::bbox3 bbox;
    bbox.begin_extend();

    math::vector3 pos;
    pos = get_cellpoint_position(coord_2d_x, coord_2d_y);
    bbox.extend(pos);

    pos = get_cellpoint_position(coord_2d_x + 1, coord_2d_y);
    bbox.extend(pos);

    pos = get_cellpoint_position(coord_2d_x + 1, coord_2d_y + 1);
    bbox.extend(pos);

    pos = get_cellpoint_position(coord_2d_x,     coord_2d_y + 1);
    bbox.extend(pos);

    const W3eCell& cell = get_cellpoint(coord_2d_x, coord_2d_y);
    if (cell.check_flag(W3eCell::WATER)) {
        const math::vector3 pos = get_cellpoint_water_position(coord_2d_x, coord_2d_y);
        bbox.extend(pos);
    }
    return bbox;
}

math::bbox3
W3e::calc_cellpoints_bbox(int32_t from_2d_x, int32_t from_2d_y, int32_t dim) const noexcept
{
    math::bbox3 bbox;
    bbox.begin_extend();

    int32_t to_x = from_2d_x + dim;
    int32_t to_y = from_2d_y + dim;

    for(int32_t cell_y = from_2d_y; cell_y <= to_y; ++cell_y) {
        for(int32_t cell_x = from_2d_x; cell_x <= to_x; ++cell_x) {
            if (!is_valid_cellpoint(cell_x, cell_y)) {
                continue;
            }
            const math::vector3 pos = get_cellpoint_position(cell_x, cell_y);
            bbox.extend(pos);
        }
    }
    return bbox;
}

//------------------------------------------------------------------------------
/**
 *   @brief Calculate cellpoint normal using a 5x5 Gaussian derivative filter.
 */
#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <utility>

//------------------------------------------------------------------------------
/**
 *   @brief Calculate cellpoint normal using a 5x5 Gaussian derivative filter.
 */
[[nodiscard]] math::vector3
W3e::calc_cellpoint_normal(const int32_t coord_2d_x, const int32_t coord_2d_y) const noexcept
{
    const int32_t max_x = get_map_2d_size_x() - 1;
    const int32_t max_y = get_map_2d_size_y() - 1;

    // Clamp 5x5 neighborhood coordinates to map boundaries to avoid out-of-bounds access
    const std::array xnc {
        std::max(0, coord_2d_x - 2),
        std::max(0, coord_2d_x - 1),
        coord_2d_x,
        std::min(max_x, coord_2d_x + 1),
        std::min(max_x, coord_2d_x + 2)
    };

    const std::array ync {
        std::max(0, coord_2d_y - 2),
        std::max(0, coord_2d_y - 1),
        coord_2d_y,
        std::min(max_y, coord_2d_y + 1),
        std::min(max_y, coord_2d_y + 2)
    };

    //  0   -X              +X
    // -Z   h00 h10 h20 h30 h40
    //      h01 h11 h21 h31 h41
    //      h02 h12 h22 h32 h42
    //      h03 h13 h23 h33 h43
    // +Z   h04 h14 h24 h34 h44

    // Integrated 5x5 Gaussian-derivative operator (combines 1D binomial smoothing
    // perpendicular to the axis with a uniform central difference along the axis).
    constexpr std::array kSmoothWeights { 1.0F, 4.0F, 6.0F, 4.0F, 1.0F };
    constexpr std::array kDerivWeights  { -2.0F, -1.0F, 0.0F, 1.0F, 2.0F };

    // Convert height deltas to actual gradients based on grid spacing (tile size)
    // and divide by the exact 5x5 kernel weight sum:
    // sum(kSmoothWeights) * sum(k * kDerivWeights) = 16 * (2*2 + 1*1 + 1*1 + 2*2) = 160.0F.
    // Evaluated at compile-time as a single constant multiplier.
    constexpr float kKernelScale = kW3MapTile2DInvSize / 160.0F;

    // Horizontal (X) and vertical (Z) height deltas weighted by Gaussian coefficients
    float j_grad = 0.0F;
    float i_grad = 0.0F;

    // Compile-time unrolled 5x5 accumulation using constant indices (satisfies CppCoreGuidelines)
    auto accumulate_cell = [&]<std::size_t R, std::size_t C>() noexcept {
        // Skip the center cell (h22) since its derivative weight is 0 along both axes
        if constexpr (R != 2 || C != 2) {
            const float hight = get_cellpoint(std::get<C>(xnc), std::get<R>(ync)).calc_total_height();

            // Accumulate weighted height delta along the X and Z axes
            j_grad += hight * (std::get<R>(kSmoothWeights) * std::get<C>(kDerivWeights));
            i_grad += hight * (std::get<R>(kDerivWeights)  * std::get<C>(kSmoothWeights));
        }
    };

    [&]<std::size_t... Rs>(std::index_sequence<Rs...>) noexcept {
        ([&]<std::size_t R>() noexcept {
            [&]<std::size_t... Cs>(std::index_sequence<Cs...>) noexcept {
                (accumulate_cell.template operator()<R, Cs>(), ...);
            }(std::make_index_sequence<5>{});
        }.template operator()<Rs>(), ...);
    }(std::make_index_sequence<5>{});

    // Apply combined tile inverse size and kernel normalization scale
    j_grad *= kKernelScale;
    i_grad *= kKernelScale;

    // Calculate the squared length of the unnormalized vector
    const float mag_sq = (j_grad * j_grad) + (i_grad * i_grad) + 1.0F;
    const float mag = 1.0F / std::sqrt(mag_sq);

    // Return the final vector. Manual normalization (.normalize()) is not needed,
    // as multiplying individual components by 'mag' yields a vector of exact length 1.0.
    return {
        -j_grad * mag,
        mag,
        i_grad * mag
    };
}

}  // namespace w3terr

