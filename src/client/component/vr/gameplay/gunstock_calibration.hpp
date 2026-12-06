#pragma once
#include "../controller_input.hpp"
#include "../spatial_math.hpp"
#include <array>
#include <string>

namespace vr::gameplay::weapons::gunstock
{
	// Called with the visual wrist targets (the same rotation that drives weapon
	// aiming) and the center-eye pose. The component feeds it from its own loop,
	// so a capture works without a held rifle and while the calibration page is
	// open. Arms nothing on its own; vr_gunstockCalibrate requests a capture.
	void observe(const controller_input::frame& input,
	             const std::array<spatial_math::anchor, 2>& targets,
	             std::array<bool, 2> tracked,
	             spatial_math::vec head_position,
	             spatial_math::vec head_forward,
	             float units_per_meter) noexcept;

	// State for the in-game calibration page (vr_options.lua, game:vrgunstock()).
	enum class phase { idle, armed, countdown };
	struct ui_state
	{
		phase current{phase::idle};
		float remaining_seconds{}, countdown_seconds{};
		bool tracking{};           // Fresh head pose and both controller wrists.
		std::string message;       // Latest prompt or result, as also logged to the console.
		float message_age_seconds{};
		bool enabled{}, latch_support{};
		std::array<float, 3> offset{}, shift{};
		unsigned long long captures{}, rejections{};
	};
	ui_state ui_snapshot();
} // namespace vr::gameplay::weapons::gunstock
